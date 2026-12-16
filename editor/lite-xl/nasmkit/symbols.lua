-- symbols.lua - knowing the program's names (a feature file of nasmkit.lua)
--
--   hover          rest the mouse on a word of a .asm/.inc file for half a
--                  second: a small box near the mouse tells what it is
--                  (a number in decimal/hex/binary/char; Struct.field: its
--                  offset and size; a register: what nklint knows about it
--                  at that line; a label or proc: where it is defined; a
--                  nasmkit macro: its syntax). Moving the mouse hides it.
--   Shift+F12      nasmkit:find-references  every use of the word at the
--                  caret in the program, in the panel "nasmkit references"
--   F2             nasmkit:rename-symbol    rename it everywhere in the
--                  program (whole words, never in strings or comments)
--   Ctrl+Alt+G     nasmkit:search-project   seek over the project, in the
--                  panel "nasmkit search"
--
--   "The program" is the nkproject's sources and include folders when the
--   file is in an nkproject; otherwise only the file, the files it
--   %includes (at any depth; not the kit's include/), and, when the name is
--   defined in one of those, the files next to it that %include that file.
--   Other programs in the same folder or its subfolders are never touched.
--
--   config.plugins.nasmkit.hover       = true   false: no hover box
--   config.plugins.nasmkit.hover_delay = 0.5    seconds of rest before it
--   config.plugins.nasmkit.search_max  = 2000   most result lines shown
local core    = require "core"
local command = require "core.command"
local keymap  = require "core.keymap"
local config  = require "core.config"
local common  = require "core.common"
local style   = require "core.style"
local syntax  = require "core.syntax"
local DocView = require "core.docview"

return function(nk)
  local C = config.plugins.nasmkit
  if C.hover == nil then C.hover = true end
  if C.hover_delay == nil then C.hover_delay = 0.5 end
  if C.search_max == nil then C.search_max = 2000 end

  local M = {}

  -- ===========================================================================
  --  Reading a line: words, numbers, strings (comments are left out)
  -- ===========================================================================
  -- tokens(text) -> list of { s =, e =, kind = "word"|"number"|"string"|"directive", text = }
  local function tokens(text)
    local out, i, n = {}, 1, #text
    while i <= n do
      local c = text:sub(i, i)
      if c == ";" then
        break
      elseif c == '"' or c == "'" or c == "`" then
        local j = i + 1
        while j <= n do
          local d = text:sub(j, j)
          if c == "`" and d == "\\" then j = j + 2
          elseif d == c then break
          else j = j + 1 end
        end
        local e = math.min(j, n)
        table.insert(out, { s = i, e = e, kind = "string", text = text:sub(i, e) })
        i = j + 1
      elseif c:match("%d") then
        local j = i
        while j < n and text:sub(j + 1, j + 1):match("[%w_%.]") do j = j + 1 end
        table.insert(out, { s = i, e = j, kind = "number", text = text:sub(i, j) })
        i = j + 1
      elseif c:match("[%a_%.%?@%$]") then
        local j = i
        while j < n and text:sub(j + 1, j + 1):match("[%w_%.%?@%$#~]") do j = j + 1 end
        local w = text:sub(i, j)
        if not w:match("^%$+$") then
          table.insert(out, { s = i, e = j, kind = "word", text = w })
        end
        i = j + 1
      elseif c == "%" then
        local j = i
        while j < n and text:sub(j + 1, j + 1):match("[%w_%%]") do j = j + 1 end
        table.insert(out, { s = i, e = j, kind = "directive", text = text:sub(i, j) })
        i = j + 1
      else
        i = i + 1
      end
    end
    return out
  end
  M.tokens = tokens

  -- ---- numbers -----------------------------------------------------------------
  local function digits(d, base)
    d = d:gsub("_", "")
    if d == "" then return nil end
    local v = 0
    for ch in d:gmatch(".") do
      local x = tonumber(ch, 36)
      if not x or x >= base then return nil end
      v = v * base + x                       -- (wraps like a 64-bit register)
    end
    return v
  end

  local PREFIX = { x = 16, h = 16, o = 8, q = 8, b = 2, y = 2, d = 10, t = 10 }
  -- a NASM number (123, 0x7b, 7bh, 0b1111011, 1111011b, 0o173, 173q, 1_000)
  -- or a character constant ('A', 'ab'): its 64-bit value, or nil
  local function parse_number(s)
    local q = s:match("^'(.*)'$") or s:match('^"(.*)"$')
    if q then
      if #q == 0 or #q > 8 then return nil end
      local v = 0
      for k = #q, 1, -1 do v = (v << 8) | q:byte(k) end
      return v
    end
    local l = s:lower()
    local p, rest = l:match("^0([xhobyqtd])([%w_]+)$")
    if p then return digits(rest, PREFIX[p]) end
    local body, suf = l:match("^(%d[%w_]*)([hqoybtd])$")
    if body then
      local v = digits(body, PREFIX[suf])
      if v then return v end
    end
    if l:match("^%d[%d_]*$") then return digits(l, 10) end
    return nil
  end
  M.parse_number = parse_number

  local function udec(n)                    -- unsigned 64-bit decimal
    if n >= 0 then return tostring(n) end
    local q = (n >> 1) // 5
    return tostring(q) .. tostring(n - q * 10)
  end

  local function binary(n)
    if n == 0 then return "0b0" end
    local bits = {}
    local v = n
    while v ~= 0 do
      table.insert(bits, 1, tostring(v & 1))
      v = v >> 1                             -- (logical shift in Lua)
    end
    local s = table.concat(bits)
    local groups = {}                        -- groups of four: 0b111_1011
    while #s > 4 do
      table.insert(groups, 1, s:sub(-4))
      s = s:sub(1, -5)
    end
    table.insert(groups, 1, s)
    return "0b" .. table.concat(groups, "_")
  end

  local ESC = { [0] = "\\0", [9] = "\\t", [10] = "\\n", [13] = "\\r" }
  local function char_text(n)
    if n == 0 then return nil end
    local out, v = {}, n
    while v ~= 0 do
      local b = v & 0xff
      if b >= 32 and b < 127 then table.insert(out, string.char(b))
      elseif ESC[b] then table.insert(out, ESC[b])
      else return nil end
      v = v >> 8
    end
    return "'" .. table.concat(out) .. "'"
  end

  local function number_lines(n, written_negative)
    local lines = {}
    if written_negative or n < 0 then
      table.insert(lines, string.format("%d (signed 64-bit)", n))
      table.insert(lines, udec(n) .. " (unsigned 64-bit)")
    else
      table.insert(lines, tostring(n))
    end
    table.insert(lines, string.format("hex 0x%x", n))
    table.insert(lines, "binary " .. binary(n))
    local ch = char_text(n)
    if ch then table.insert(lines, "char " .. ch) end
    return lines
  end
  M.number_lines = number_lines

  -- ---- registers ------------------------------------------------------------------
  local REG = {}                            -- every name -> its full name
  for _, t in ipairs({ { "rax", "a" }, { "rbx", "b" }, { "rcx", "c" }, { "rdx", "d" } }) do
    for _, n in ipairs({ t[1], "e" .. t[2] .. "x", t[2] .. "x", t[2] .. "l", t[2] .. "h" }) do REG[n] = t[1] end
  end
  for _, t in ipairs({ { "rsi", "si" }, { "rdi", "di" }, { "rbp", "bp" }, { "rsp", "sp" } }) do
    for _, n in ipairs({ t[1], "e" .. t[2], t[2], t[2] .. "l" }) do REG[n] = t[1] end
  end
  for i = 8, 15 do
    for _, suf in ipairs({ "", "d", "w", "b" }) do REG["r" .. i .. suf] = "r" .. i end
  end
  for i = 0, 31 do
    for _, p in ipairs({ "xmm", "ymm", "zmm" }) do REG[p .. i] = "xmm" .. i end
  end
  for _, n in ipairs({ "rip", "cs", "ds", "es", "fs", "gs", "ss", "k0", "k1", "k2", "k3",
                       "k4", "k5", "k6", "k7", "st0", "st1", "st2", "st3", "st4", "st5", "st6", "st7" }) do
    REG[n] = REG[n] or n
  end
  M.registers = REG

  -- ===========================================================================
  --  The project's files and their lines (open documents win over the disk)
  -- ===========================================================================
  local function open_doc_of(path)
    for _, d in ipairs(core.docs) do
      if d.abs_filename == path then return d end
    end
  end

  local disk_cache = {}                     -- path -> { mtime, lines }
  local function file_lines(path)
    local d = open_doc_of(path)
    if d then
      local out = {}
      for i, l in ipairs(d.lines) do out[i] = l:gsub("\n$", "") end
      return out
    end
    local info = system.get_file_info(path)
    if not info then return {} end
    local c = disk_cache[path]
    if c and c.mtime == info.modified and c.size == info.size then return c.lines end
    local f = io.open(path, "rb")
    if not f then return {} end
    local text = f:read("a"); f:close()
    local out = {}
    for l in (text .. "\n"):gmatch("(.-)\n") do table.insert(out, l) end
    if text:sub(-1) == "\n" then table.remove(out) end
    disk_cache[path] = { mtime = info.modified, size = info.size, lines = out }
    return out
  end

  local function kit_include() return nk.root() .. PATHSEP .. "include" end

  -- the project's own .asm/.inc files (not the kit's include/ folder)
  local function project_files(root)
    local out = {}
    local inc = kit_include()
    for _, p in ipairs(nk.source_files(root)) do
      if root == inc or common.dirname(p) ~= inc then table.insert(out, p) end
    end
    return out
  end

  -- ---- the files that make up the program of a file ------------------------------
  local function exists(p)
    local info = p and system.get_file_info(p)
    return info and info.type == "file"
  end

  local function norm(p)
    local ok, r = pcall(common.normalize_path, p)
    return ok and r or p
  end

  -- the files PATH %includes, found like nkbuild/nasm find them: next to the
  -- including file, next to the first file, in the first file's include/
  -- (the kit's include/ is left out: those are not the program's files)
  local function included_files(path, start_dir)
    local out = {}
    local here = common.dirname(path)
    local inc = kit_include()
    for _, l in ipairs(file_lines(path)) do
      local dir, name = l:match("^%s*(%%%a+)%s+[\"<]([^\">]+)[\">]")
      if dir and dir:lower() == "%include" then
        local cands
        if name:sub(1, 1) == "/" then cands = { name }
        else cands = { here .. PATHSEP .. name, start_dir .. PATHSEP .. name,
                       start_dir .. PATHSEP .. "include" .. PATHSEP .. name } end
        for _, c in ipairs(cands) do
          c = norm(c)
          if exists(c) then
            if common.dirname(c) ~= inc then table.insert(out, c) end
            break
          end
        end
      end
    end
    return out
  end

  -- PATH and everything it %includes, at any depth: a list, and a set
  local function include_closure(path)
    local start_dir = common.dirname(path)
    local list, set = {}, {}
    local function add(p)
      if set[p] then return end
      set[p] = true
      table.insert(list, p)
      for _, q in ipairs(included_files(p, start_dir)) do add(q) end
    end
    add(norm(path))
    return list, set
  end
  M.include_closure = include_closure

  -- program_files(path, name, wide) -> files, root, in_project
  -- with an nkproject: the project's files. Otherwise PATH and what it
  -- %includes; with WIDE and a NAME defined in one of those files, also the
  -- files in PATH's folder (and below) that %include the defining file (a
  -- shared .inc: the programs using it use the name too)
  local function program_files(path, name, wide)
    local root = nk.project_root_of(path)
    if system.get_file_info(root .. PATHSEP .. "nkproject") then
      return project_files(root), root, true
    end
    local list, set = include_closure(path)
    if wide and name then
      local def_files = {}
      for _, h in ipairs(M.find_definitions(name, list)) do def_files[h.path] = true end
      if next(def_files) then
        for _, cand in ipairs(project_files(root)) do
          if not set[cand] then
            local cl, cs = include_closure(cand)
            local uses = false
            for p in pairs(def_files) do if cs[p] then uses = true; break end end
            if uses then
              for _, p in ipairs(cl) do
                if not set[p] then set[p] = true; table.insert(list, p) end
              end
            end
          end
        end
      end
    end
    return list, root, false
  end
  M.program_files = program_files

  local function kit_files()
    local out = {}
    local inc = kit_include()
    for _, name in ipairs(system.list_dir(inc) or {}) do
      if name:match("%.inc$") then table.insert(out, inc .. PATHSEP .. name) end
    end
    table.sort(out)
    return out
  end

  local function rel(path, root)
    if root and path:sub(1, #root + 1) == root .. PATHSEP then return path:sub(#root + 2) end
    local kit = nk.root()
    if path:sub(1, #kit + 1) == kit .. PATHSEP then return path:sub(#kit + 2) end
    return path
  end

  -- the global label each line belongs to (for local labels .x)
  local function line_scopes(lines)
    local scopes, scope = {}, ""
    for i, text in ipairs(lines) do
      local name = text:match("^%s*([%a_%?][%w_%.%?@%$#~]*)%s*:")
                or text:match("^%s*proc%s+([%a_%?][%w_%.%?@%$#~]*)")
                or text:match("^%s*cfunc%s+([%a_%?][%w_%.%?@%$#~]*)")
                or text:match("^%s*testcase%s+([%a_%?][%w_%.%?@%$#~]*)")
                or text:match("^%s*struc%s+([%a_%?][%w_%.%?@%$#~]*)")
      if not name then
        local n, kw = text:match("^([%a_%?][%w_%.%?@%$#~]*)%s+(%a+)")
        if n and (kw:match("^d[bwdqto]$") or kw:match("^res[bwdqtoyz]$") or kw == "times") then name = n end
      end
      if name and not name:match("^%.%.@") then scope = name end
      scopes[i] = scope
    end
    return scopes
  end

  -- the full name of a word on a line: .x inside list_load is list_load.x
  local function full_name(word, scope)
    if word:sub(1, 1) == "." and word:sub(1, 3) ~= "..@" then return scope .. word end
    return word
  end

  -- ===========================================================================
  --  Definitions, structures and constants
  -- ===========================================================================
  local RES = { b = 1, w = 2, d = 4, q = 8, t = 10, o = 16, y = 32, z = 64 }

  -- a NASM expression: numbers, names (through lookup), + - * / % << >> & | ( )
  local function eval(expr, lookup)
    local s, pos = expr, 1
    local function skip() pos = s:find("%S", pos) or #s + 1 end
    local parse
    local function atom()
      skip()
      local c = s:sub(pos, pos)
      if c == "(" then
        pos = pos + 1
        local v = parse()
        skip()
        if s:sub(pos, pos) ~= ")" then error("no )") end
        pos = pos + 1
        return v
      elseif c == "-" then pos = pos + 1; return -atom()
      elseif c == "+" then pos = pos + 1; return atom()
      elseif c == "~" then pos = pos + 1; return ~atom()
      end
      local q = s:match("^'[^']*'", pos)
      if q then pos = pos + #q; return parse_number(q) or error("bad char") end
      local num = s:match("^%d[%w_]*", pos)
      if num then
        pos = pos + #num
        return parse_number(num) or error("bad number")
      end
      local name = s:match("^[%a_%.%?@][%w_%.%?@%$#~]*", pos)
      if name then
        pos = pos + #name
        local v = lookup(name)
        if v == nil then error("unknown " .. name) end
        return v
      end
      error("bad expression")
    end
    local function binop(next_level, ops)
      return function()
        local v = next_level()
        while true do
          skip()
          local op
          for _, o in ipairs(ops) do
            if s:sub(pos, pos + #o - 1) == o then op = o; break end
          end
          if not op then return v end
          pos = pos + #op
          local r = next_level()
          if op == "*" then v = v * r
          elseif op == "/" or op == "//" then v = v // r
          elseif op == "%" or op == "%%" then v = v % r
          elseif op == "+" then v = v + r
          elseif op == "-" then v = v - r
          elseif op == "<<" then v = v << r
          elseif op == ">>" then v = v >> r
          elseif op == "&" then v = v & r
          elseif op == "|" then v = v | r
          elseif op == "^" then v = v ~ r end
        end
      end
    end
    local mul = binop(atom, { "//", "%%", "*", "/", "%" })
    local add = binop(mul, { "+", "-" })
    local shift = binop(add, { "<<", ">>" })
    local band = binop(shift, { "&" })
    local bxor = binop(band, { "^" })
    parse = binop(bxor, { "|" })
    local ok, v = pcall(function()
      local r = parse()
      skip()
      if pos <= #s then error("trailing text") end
      return r
    end)
    if ok and math.type(v) == "integer" then return v end
    return nil
  end
  M.eval = eval

  -- scan files for strucs and constants
  -- returns { strucs = { name -> { path, line, items, fields } },
  --           consts = { name -> { path, line, expr, text } }, value = fn(name) }
  local function scan(files)
    local strucs, consts = {}, {}
    for _, path in ipairs(files) do
      local lines = file_lines(path)
      local cur
      for i, raw in ipairs(lines) do
        local text = raw:gsub(";.*$", "")
        local sname = text:match("^%s*struc%s+([%a_%?][%w_%.%?@%$#~]*)")
        if sname then
          cur = { path = path, line = i, items = {}, name = sname }
          if not strucs[sname] then strucs[sname] = cur end
        elseif cur and text:match("^%s*endstruc") then
          cur = nil
        elseif cur then
          local fname, rest = text:match("^%s*(%.[%w_%.%?@%$#~]+)%s*:?%s*(.*)$")
          if fname then
            table.insert(cur.items, { field = fname, line = i })
            text = rest
          end
          local kind, count = text:match("^%s*res([bwdqtoyz])%s+(.-)%s*$")
          if kind then
            table.insert(cur.items, { size = RES[kind], count = count })
          else
            local dk, vals = text:match("^%s*d([bwdqto])%s+(.-)%s*$")
            if dk then
              local nvals = 1
              for _ in vals:gmatch(",") do nvals = nvals + 1 end
              table.insert(cur.items, { size = RES[dk], count = tostring(nvals) })
            end
            local al = text:match("^%s*alignb?%s+(.-)%s*$")
            if al then table.insert(cur.items, { align = al }) end
          end
        else
          local n, expr = text:match("^%s*([%a_%?][%w_%.%?@%$#~]*)%s*:?%s+equ%s+(.-)%s*$")
          if not n then n, expr = text:match("^%s*%%i?define%s+([%a_%?][%w_%.%?@%$#~]*)%s+(.-)%s*$") end
          if not n then n, expr = text:match("^%s*%%i?assign%s+([%a_%?][%w_%.%?@%$#~]*)%s+(.-)%s*$") end
          if n and not consts[n] then
            consts[n] = { path = path, line = i, expr = expr, text = raw:gsub("^%s+", "") }
          end
        end
      end
    end
    local busy = {}
    local value
    local function layout(st)
      if st.fields then return st end
      st.fields, st.by_name = {}, {}
      local off = 0
      for _, it in ipairs(st.items) do
        if it.field then
          local f = { name = it.field, line = it.line, offset = off }
          table.insert(st.fields, f)
          st.by_name[it.field] = f
        elseif off and it.size then
          local n = eval(it.count, value)
          off = n and off + it.size * n or nil
        elseif off and it.align then
          local a = eval(it.align, value)
          off = (a and a > 0) and ((off + a - 1) // a * a) or nil
        end
      end
      st.size = off
      for k, f in ipairs(st.fields) do
        local nxt = st.fields[k + 1]
        local stop = nxt and nxt.offset or st.size
        f.size = (stop and f.offset) and stop - f.offset or nil
      end
      return st
    end
    function value(name)
      if busy[name] then return nil end
      busy[name] = true
      local v
      local c = consts[name]
      if c then
        v = eval(c.expr, value)
      else
        local base = name:match("^(.+)_size$")
        if base and strucs[base] then v = layout(strucs[base]).size end
        local sn, fn = name:match("^([^%.]+)(%..+)$")
        if not v and sn and strucs[sn] then
          local f = layout(strucs[sn]).by_name[fn]
          v = f and f.offset
        end
      end
      busy[name] = nil
      return v
    end
    return { strucs = strucs, consts = consts, value = value, layout = layout }
  end
  M.scan = scan

  -- the definition lines of a (full) name in FILES: { path, line, text, kind }
  local function find_definitions(name, files)
    local hits = {}
    local pats = nk.definition_patterns(name)
    table.remove(pats)                       -- (the last one is "extern")
    local scope_part, local_part = name:match("^([^%.]+)(%..+)$")
    local key = local_part or name
    for _, path in ipairs(files) do
      local lines = file_lines(path)
      local scopes
      for i, text in ipairs(lines) do
        if text:find(key, 1, true) then
          local found = false
          for _, p in ipairs(pats) do
            if text:match(p) then found = true; break end
          end
          if not found and local_part then
            -- .x: inside the label x belongs to
            scopes = scopes or line_scopes(lines)
            local lp = local_part:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
            if scopes[i] == scope_part and (text:match("^%s*" .. lp .. "%s*:") or text:match("^%s*" .. lp .. "%s")) then
              found = true
            end
          end
          if found then
            table.insert(hits, { path = path, line = i, text = text:gsub("^%s+", ""):gsub("%s+$", "") })
          end
        end
      end
    end
    return hits
  end
  M.find_definitions = find_definitions

  -- ---- names that cannot be used for a symbol ---------------------------------------
  local instr_cache
  local function instructions()
    if instr_cache then return instr_cache end
    instr_cache = {}
    for _, s in ipairs(syntax.items) do
      if s.name == "x86 Assembly" then
        for k, v in pairs(s.symbols or {}) do
          if v == "keyword" then instr_cache[k:lower()] = true end
        end
      end
    end
    for name, e in pairs(nk.docs()) do
      if e.rank == 2 and name:match("^[%a][%w]*$") then instr_cache[name] = true end
    end
    for _, w in ipairs({ "db", "dw", "dd", "dq", "dt", "do", "dy", "dz", "resb", "resw", "resd",
                         "resq", "rest", "reso", "resy", "resz", "equ", "times", "section",
                         "segment", "global", "extern", "default", "bits", "align", "alignb",
                         "struc", "endstruc", "istruc", "iend", "at", "incbin", "byte", "word",
                         "dword", "qword", "tword", "oword", "yword", "zword", "rel", "abs",
                         "strict", "near", "far", "short", "seg", "wrt", "common", "static" }) do
      instr_cache[w] = true
    end
    return instr_cache
  end

  local function kit_macro(word)
    local e = nk.docs()[word:lower()]
    if e and e.rank == 1 then return e end
  end

  local kit_macro_names
  local function is_macro(word, files)
    if kit_macro(word) then return true end
    if not kit_macro_names then
      kit_macro_names = {}
      for _, p in ipairs(kit_files()) do
        for _, l in ipairs(file_lines(p)) do
          local m = l:match("^%s*%%i?macro%s+([%.%w_]+)")
          if m then kit_macro_names[m:lower()] = true end
        end
      end
    end
    if kit_macro_names[word:lower()] then return true end
    for _, p in ipairs(files or {}) do
      for _, l in ipairs(file_lines(p)) do
        local m = l:match("^%s*%%i?macro%s+([%.%w_]+)")
        if m and m:lower() == word:lower() then return true end
      end
    end
    return false
  end

  -- the range of the proc (or cfunc) around line: first, last (or nil)
  local function proc_range(lines, line)
    local first
    for i = line, 1, -1 do
      local t = lines[i]
      if t:match("^%s*endproc") and i < line then return nil end
      if t:match("^%s*proc%s") or t:match("^%s*cfunc%s") then first = i; break end
    end
    if not first then return nil end
    for i = first + 1, #lines do
      if lines[i]:match("^%s*endproc") or lines[i]:match("^%s*proc%s") then return first, i end
    end
    return first, #lines
  end

  -- arguments and locals of the proc starting at line
  local function proc_names(lines, first, last)
    local names = {}
    local args = lines[first]:gsub(";.*$", ""):match("^%s*proc%s+[^,]+,(.*)$")
    for a in (args or ""):gmatch("[^,]+") do
      a = a:match("^%s*([%a_][%w_]*)")
      if a then names[a] = true end
    end
    for i = first + 1, last do
      local l = lines[i]:gsub(";.*$", ""):match("^%s*local%s+(.*)$")
      for a in (l or ""):gmatch("[^,]+") do
        a = a:match("^%s*([%a_][%w_]*)")
        if a then names[a] = true end
      end
    end
    return names
  end

  -- ===========================================================================
  --  Hover
  -- ===========================================================================
  -- the token at (line, col) of a doc: tok, its line's tokens, index
  local function token_at(doc, line, col)
    local text = (doc.lines[line] or ""):gsub("\n$", "")
    local toks = tokens(text)
    for k, t in ipairs(toks) do
      if col >= t.s and col <= t.e then return t, toks, k, text end
    end
  end

  local function is_unary_minus(text, toks, k)
    local t = toks[k]
    local before = text:sub(1, t.s - 1)
    if not before:match("%-%s*$") then return false end
    local prev = before:gsub("%-%s*$", "")
    if prev:match("^%s*$") or prev:match("[,%(%[%+%*/=]%s*$") then return true end
    -- "push -5": the word before is the line's instruction
    local first = toks[1]
    return k >= 2 and toks[k - 1] == first and first.kind == "word"
           and prev:gsub("%s+$", "") == text:sub(1, first.e)
  end

  local function nklint_state(doc, line, reg)
    local text = table.concat(doc.lines)
    local out, rc = nk.run_capture({ "python3", "-I", nk.root() .. "/tools/nklint", "--state", "--stdin",
                                     doc.abs_filename, tostring(line), reg },
                                   { input = text, stdout_only = true })
    if rc ~= 0 then return nil end
    return (out:gsub("%s+$", ""))
  end

  local function where(hit, root)
    return rel(hit.path, root) .. ":" .. hit.line .. ": " .. hit.text
  end

  -- hover(doc, line, col) -> list of text lines, or nil (may run nklint: call
  -- it from a thread)
  function M.hover(doc, line, col)
    if not (doc and doc.abs_filename) then return nil end
    local tok, toks, k, text = token_at(doc, line, col)
    if not tok then return nil end
    -- numbers and character constants
    if tok.kind == "number" or (tok.kind == "string" and tok.text:sub(1, 1) == "'") then
      local n = parse_number(tok.text)
      if not n then return nil end
      if is_unary_minus(text, toks, k) then return number_lines(-n, true) end
      return number_lines(n, false)
    end
    if tok.kind ~= "word" then return nil end
    local word = tok.text
    -- registers: what nklint knows here
    local reg = REG[word:lower()]
    if reg then
      local s = nklint_state(doc, line, word:lower())
      if not s or s == "" then return { word .. ": a register" } end
      if word:lower() ~= reg then
        s = s:gsub("^" .. reg .. ":", word:lower() .. " (part of " .. reg .. "):")
      end
      return { s }
    end
    local lines = file_lines(doc.abs_filename)
    local scope = line_scopes(lines)[line] or ""
    local name = full_name(word, scope)
    local prog, root = program_files(doc.abs_filename, nil, false)
    -- a nasmkit macro: its syntax
    local e = kit_macro(word)
    if e and e.syntax and e.syntax ~= "" then
      local out = {}
      for part in (e.syntax .. "   |   "):gmatch("(.-)   |   ") do table.insert(out, part) end
      if e.summary and e.summary ~= "" then table.insert(out, e.summary) end
      return out
    end
    -- structures and constants
    local files = {}
    for _, p in ipairs(prog) do table.insert(files, p) end
    for _, p in ipairs(kit_files()) do table.insert(files, p) end
    local info = scan(files)
    local sn, fn = name:match("^([^%.]+)(%..+)$")
    if sn and info.strucs[sn] then
      local st = info.layout(info.strucs[sn])
      local f = st.by_name[fn]
      if f then
        local function num(v) return v and string.format("%d (0x%x)", v, v) or "?" end
        return { string.format("%s: offset %s, size %s", name, num(f.offset), f.size and tostring(f.size) or "?"),
                 string.format("in struc %s (%s bytes), %s:%d", sn, st.size and tostring(st.size) or "?",
                               rel(st.path, root), f.line) }
      end
    end
    local st = info.strucs[name] or info.strucs[(name:match("^(.+)_size$") or "")]
    if st then
      info.layout(st)
      local out = { string.format("struc %s: %s bytes, %d fields", st.name, st.size and tostring(st.size) or "?", #st.fields) }
      for i, f in ipairs(st.fields) do
        if i > 8 then table.insert(out, "  ..."); break end
        table.insert(out, string.format("  %-10s offset %s, size %s", f.name, f.offset and tostring(f.offset) or "?",
                                        f.size and tostring(f.size) or "?"))
      end
      table.insert(out, string.format("%s:%d", rel(st.path, root), st.line))
      return out
    end
    local c = info.consts[name]
    if c then
      local v = info.value(name)
      local out = {}
      if v then table.insert(out, string.format("%s = %d (0x%x)", name, v, v)) end
      table.insert(out, string.format("%s:%d: %s", rel(c.path, root), c.line, c.text))
      return out
    end
    -- an argument or local variable of the proc around the line
    local first, last = proc_range(lines, line)
    if first and proc_names(lines, first, last)[word] then
      local is_arg = (lines[first]:gsub(";.*$", ""):match("^%s*proc%s+[^,]+,(.*)$") or ""):find("%f[%w_]" .. word .. "%f[^%w_]")
      return { string.format("%s: %s of proc %s (a frame slot: write [%s])", word, is_arg and "argument" or "local variable",
                             (lines[first]:match("^%s*proc%s+([^,%s;]+)") or "?"), word),
               string.format("%s:%d: %s", rel(doc.abs_filename, root), first, (lines[first]:gsub("^%s+", ""))) }
    end
    -- labels, procs, macros of the program: where they are defined
    local hits = find_definitions(name, word:sub(1, 1) == "." and { doc.abs_filename } or files)
    if #hits > 0 then
      local h = hits[1]
      local out = {}
      local pname, args = h.text:match("^proc%s+([^,%s;]+)%s*,?%s*([^;]*)")
      if pname then
        args = args:gsub("%s+$", "")
        table.insert(out, string.format("proc %s(%s)", pname, args))
      elseif h.text:match("^%%i?macro") then
        table.insert(out, "macro " .. name)
      elseif h.text:match("^cfunc") then
        table.insert(out, "cfunc " .. name)
      else
        table.insert(out, "label " .. name)
      end
      for i, hit in ipairs(hits) do
        if i > 3 then table.insert(out, string.format("(and %d more)", #hits - 3)); break end
        table.insert(out, where(hit, root))
      end
      return out
    end
    -- an instruction: its summary
    local ie = nk.docs()[word:lower()]
    if ie and ie.rank == 2 and ie.summary ~= "" then return { word:upper() .. ": " .. ie.summary } end
    return nil
  end

  -- ---- the box near the mouse ----------------------------------------------------
  local tip = nil                -- { view, x, y, lines, change, scroll }
  local mouse = { view = nil, x = 0, y = 0, t = 0, done = true }
  M.last_drawn = nil             -- the lines the box last drew (for the tests)

  local function hide_tip()
    if tip then tip = nil; core.redraw = true end
  end
  M.hide_tip = hide_tip
  function M.tip() return tip and tip.lines end

  local function draw_tip()
    if not tip then return end
    local font = style.font
    local lh = font:get_height()
    local pad = math.floor(style.padding.x / 2)
    local w = 0
    for _, l in ipairs(tip.lines) do w = math.max(w, font:get_width(l)) end
    w = w + 2 * pad
    local h = #tip.lines * lh + 2 * pad
    local rv = core.root_view
    local x = tip.x + math.floor(12 * SCALE)
    local y = tip.y + math.floor(20 * SCALE)
    if x + w > rv.size.x then x = math.max(0, rv.size.x - w - 2) end
    if y + h > rv.size.y then y = math.max(0, tip.y - h - math.floor(6 * SCALE)) end
    renderer.draw_rect(x - 1, y - 1, w + 2, h + 2, style.divider)
    renderer.draw_rect(x, y, w, h, style.background3 or style.background2)
    for i, l in ipairs(tip.lines) do
      renderer.draw_text(font, l, x + pad, y + pad + (i - 1) * lh, i == 1 and style.accent or style.text)
    end
    M.last_drawn = tip.lines
  end

  local dv_draw = DocView.draw
  function DocView:draw(...)
    local r = dv_draw(self, ...)
    if tip and tip.view == self then core.root_view:defer_draw(draw_tip) end
    return r
  end

  local dv_moved = DocView.on_mouse_moved
  function DocView:on_mouse_moved(x, y, ...)
    local r = dv_moved(self, x, y, ...)
    if mouse.view ~= self or math.abs(x - mouse.x) > 2 or math.abs(y - mouse.y) > 2 then
      mouse.view, mouse.x, mouse.y, mouse.t, mouse.done = self, x, y, system.get_time(), false
      hide_tip()
    end
    return r
  end

  local dv_left = DocView.on_mouse_left
  function DocView:on_mouse_left(...)
    mouse.view, mouse.done = nil, true
    hide_tip()
    return dv_left(self, ...)
  end

  local function is_source(doc)
    local f = doc and doc.abs_filename
    return f and (f:match("%.asm$") or f:match("%.inc$") or f:match("%.mac$"))
  end

  -- the hover text for the mouse at (x, y) over view (nil: not over a word)
  function M.hover_at(view, x, y)
    if not (view and view:is(DocView) and is_source(view.doc)) or view.hovering_gutter then return nil end
    local line, col = view:resolve_screen_position(x, y)
    local tok = token_at(view.doc, line, col)
    if not tok then return nil end
    local x1 = view:get_line_screen_position(line, tok.s)
    local x2 = view:get_line_screen_position(line, tok.e + 1)
    local _, ly = view:get_line_screen_position(line)
    if x < x1 or x >= x2 or y < ly or y >= ly + view:get_line_height() then return nil end
    return M.hover(view.doc, line, col)
  end

  core.add_thread(function()
    while true do
      if tip then
        local v = tip.view
        if v.doc:get_change_id() ~= tip.change or v.scroll.y ~= tip.scroll
           or not core.root_view.root_node:get_node_for_view(v) then
          hide_tip()
        end
      end
      if C.hover and not mouse.done and mouse.view and system.get_time() - mouse.t >= C.hover_delay then
        mouse.done = true
        local v, t0 = mouse.view, mouse.t
        local ok, lines = pcall(M.hover_at, v, mouse.x, mouse.y)
        if ok and lines and #lines > 0 and mouse.view == v and mouse.t == t0 then
          tip = { view = v, x = mouse.x, y = mouse.y, lines = lines,
                  change = v.doc:get_change_id(), scroll = v.scroll.y }
          core.redraw = true
        elseif not ok then
          core.log_quiet("nasmkit: hover: %s", tostring(lines))
        end
      end
      coroutine.yield(0.05)
    end
  end)

  -- ===========================================================================
  --  References
  -- ===========================================================================
  -- what the word at (line, col) of doc stands for:
  -- { word, name (full), scope, files, only = { path, first, last } or nil }
  local function symbol_at(doc, line, col)
    local tok = token_at(doc, line, col)
    if not (tok and tok.kind == "word") then return nil end
    local lines = file_lines(doc.abs_filename)
    local scope = line_scopes(lines)[line] or ""
    local word = tok.text
    local sym = { word = word, name = full_name(word, scope), scope = scope }
    sym.program, sym.root, sym.in_project = program_files(doc.abs_filename, sym.name, true)
    if word:sub(1, 1) == "." and word:sub(1, 3) ~= "..@" then
      sym.files = { doc.abs_filename }
      sym.is_local = true
    else
      sym.files = sym.program
      local first, last = proc_range(lines, line)
      if first and proc_names(lines, first, last)[word] then
        sym.files = { doc.abs_filename }
        sym.only = { first = first, last = last }
        sym.kind = "argument"
      end
    end
    return sym
  end

  -- every place SYM is used: { path, line, s, e (the part that is the name),
  -- text, def }
  local function references(sym, files)
    local out = {}
    local name = sym.name
    local is_struc = false
    local key = name:match("^[^%.]+(%..+)$") or name
    for _, path in ipairs(files or sym.files) do
      local lines = file_lines(path)
      local scopes
      local first, last = 1, #lines
      if sym.only then first, last = sym.only.first, sym.only.last end
      for i = first, last do
        local text = lines[i]
        if text:find(key, 1, true) then
          scopes = scopes or line_scopes(lines)
          local toks = tokens(text)
          for k, t in ipairs(toks) do
            if t.kind == "word" then
              local is_loc = t.text:sub(1, 1) == "." and t.text:sub(1, 3) ~= "..@"
              local tf = is_loc and (scopes[i] .. t.text) or t.text
              local s, e
              if tf == name then
                if is_loc then s, e = t.s, t.e
                elseif sym.is_local then s, e = t.s + #sym.scope, t.e    -- scope.x: the .x
                else s, e = t.s, t.e end
              elseif not sym.is_local and not is_loc and tf:sub(1, #name + 1) == name .. "." then
                s, e = t.s, t.s + #name - 1           -- Struct.field, label.local
              elseif not sym.is_local and not is_loc and tf == name .. "_size" then
                s, e = t.s, t.s + #name - 1
              end
              if s then
                local after = text:sub(t.e + 1):match("^%s*(.)")
                local def = (k == 1 and after == ":" and s == t.s)
                if not def and k <= 2 and s == t.s and e == t.e then
                  local w1 = toks[1].text:lower()
                  def = (k == 2 and (w1 == "proc" or w1 == "cfunc" or w1 == "struc" or w1 == "%macro"
                                     or w1 == "%imacro" or w1 == "%define" or w1 == "%assign"))
                        or (k == 1 and toks[2] and toks[2].text:lower() == "equ")
                        or (k == 1 and sym.is_local and toks[2] and toks[2].kind == "word"
                            and toks[2].text:lower():match("^res[bwdqtoyz]$"))
                end
                if sym.kind == "argument" and k >= 3 and toks[1].text == "proc" then def = true end
                if sym.kind == "argument" and toks[1].text == "local" then def = true end
                table.insert(out, { path = path, line = i, s = s, e = e, text = text, def = def })
              end
            end
          end
        end
      end
    end
    return out
  end
  M.references = function(doc, line, col)
    local sym = symbol_at(doc, line, col)
    if not sym then return nil end
    return references(sym), sym
  end

  local function show_references(doc, line, col)
    local sym = symbol_at(doc, line, col)
    if not sym then
      core.warn("nasmkit: no name at the caret")
      return
    end
    local refs = references(sym)
    -- a name of the kit (NkBuf, a library routine): show its definition too
    local has_def = false
    for _, r in ipairs(refs) do if r.def then has_def = true end end
    if not has_def and not sym.is_local and not sym.only then
      for _, r in ipairs(references(sym, kit_files())) do
        if r.def then table.insert(refs, r) end
      end
    end
    local rows, text = {}, {}
    local files, nfiles, seen = {}, 0, {}
    for _, r in ipairs(refs) do
      if not files[r.path] then files[r.path] = true; nfiles = nfiles + 1 end
    end
    table.sort(refs, function(a, b)
      if a.def ~= b.def then return a.def end
      if a.path ~= b.path then return rel(a.path, sym.root) < rel(b.path, sym.root) end
      if a.line ~= b.line then return a.line < b.line end
      return a.s < b.s
    end)
    table.insert(text, string.format("references to %s: %d in %d file%s (* = definition; double-click or Enter: go there)",
                                     sym.name, #refs, nfiles, nfiles == 1 and "" or "s"))
    rows[1] = false
    for _, r in ipairs(refs) do
      local key = r.path .. ":" .. r.line
      if not seen[key] then
        seen[key] = true
        table.insert(text, string.format("%s %s:%d: %s", r.def and "*" or " ", rel(r.path, sym.root), r.line,
                                         (r.text:gsub("^%s+", ""))))
        rows[#text] = r
      end
    end
    nk.show_panel("nasmkit references", table.concat(text, "\n"), function(n)
      local r = rows[n]
      if r then
        nk.jump_to(r.path, r.line)
        local d = core.active_view.doc
        if d then d:set_selection(r.line, r.e + 1, r.line, r.s) end
      end
    end)
    return refs
  end
  M.show_references = show_references

  -- ===========================================================================
  --  Rename
  -- ===========================================================================
  -- plan(doc, line, col) -> sym, refs, nfiles, closed (the files that are not
  -- open: they are written to disk)   or nil, reason
  local function rename_plan(doc, line, col)
    local sym = symbol_at(doc, line, col)
    if not sym then return nil, "no name at the caret" end
    local w = sym.word:gsub("^%.", "")
    if REG[sym.word:lower()] then return nil, sym.word .. " is a register" end
    if instructions()[sym.word:lower()] then return nil, sym.word .. " is an instruction or directive" end
    if not sym.is_local and not sym.only and is_macro(sym.word, {}) then
      return nil, sym.word .. " is a nasmkit macro (it lives in the kit, not in your program)"
    end
    local refs = references(sym)
    if #refs == 0 then return nil, "no uses of " .. sym.word .. " found" end
    if not sym.is_local and not sym.only then
      local has_def = false
      for _, r in ipairs(refs) do if r.def then has_def = true end end
      if not has_def then
        for _, r in ipairs(references(sym, kit_files())) do
          if r.def then return nil, sym.name .. " is defined in the kit (" .. rel(r.path) .. "), not in your program" end
        end
      end
    end
    local files, nfiles, closed = {}, 0, {}
    for _, r in ipairs(refs) do
      if not files[r.path] then
        files[r.path] = true; nfiles = nfiles + 1
        if not open_doc_of(r.path) then table.insert(closed, rel(r.path, sym.root)) end
      end
    end
    table.sort(closed)
    return sym, refs, nfiles, closed
  end

  -- is NEW a good new name for SYM? nil, or the reason it is not
  local function refuse(sym, new)
    if sym.is_local then
      if not new:match("^%.[%a_%?][%w_%.%?@%$#~]*$") then
        return "a local label's new name must start with a dot and be a name (.like_this)"
      end
    else
      if not new:match("^[%a_%?][%w_%?@%$#~]*$") then
        return "'" .. new .. "' is not a name (letters, digits, _ ? @ $ # ~; not a digit first)"
      end
    end
    if new == sym.word then return "that is its name already" end
    local bare = new:gsub("^%.", "")
    if REG[bare:lower()] then return new .. " is a register" end
    if instructions()[bare:lower()] then return new .. " is an instruction or directive" end
    if is_macro(bare, sym.program) then return new .. " is a macro name" end
    -- already a name of the program (or of the kit)?
    local other = { word = new, name = full_name(new, sym.scope), scope = sym.scope, root = sym.root,
                    files = sym.files, program = sym.program, only = sym.only, is_local = sym.is_local, kind = sym.kind }
    local used = references(other)
    if #used > 0 then
      local u = used[1]
      return string.format("%s already exists (%s:%d)", new, rel(u.path, sym.root), u.line)
    end
    if not sym.is_local and #find_definitions(new, kit_files()) > 0 then
      return new .. " already exists in the kit's include files"
    end
    if sym.only then
      -- an argument must not take the name of a label, proc or constant
      local all = find_definitions(new, sym.program)
      if #all > 0 then
        return string.format("%s already exists (%s:%d)", new, rel(all[1].path, sym.root), all[1].line)
      end
    end
    return nil
  end
  M.refuse = function(doc, line, col, new)
    local sym, why = rename_plan(doc, line, col)
    if not sym then return why end
    return refuse(sym, new)
  end

  -- apply: open documents are edited in place (one Ctrl+Z undoes a file's
  -- changes; they are not saved), the other files are written to disk
  local function apply_rename(sym, refs, new)
    local by_file = {}
    for _, r in ipairs(refs) do
      by_file[r.path] = by_file[r.path] or {}
      table.insert(by_file[r.path], r)
    end
    local nplaces, nfiles, written, edited = 0, 0, {}, {}
    for path, list in pairs(by_file) do
      table.sort(list, function(a, b)
        if a.line ~= b.line then return a.line > b.line end
        return a.s > b.s
      end)
      local repl = new
      local d = open_doc_of(path)
      if d then
        for _, r in ipairs(list) do
          d:remove(r.line, r.s, r.line, r.e + 1)
          d:insert(r.line, r.s, repl)
        end
        table.insert(edited, rel(path, sym.root))
      else
        local f = io.open(path, "rb")
        if not f then return nil, "cannot read " .. path end
        local text = f:read("a"); f:close()
        local lines = {}
        for l in (text .. "\n"):gmatch("(.-)\n") do table.insert(lines, l) end
        local final_nl = text:sub(-1) == "\n"
        if final_nl then table.remove(lines) end
        for _, r in ipairs(list) do
          local l = lines[r.line]
          lines[r.line] = l:sub(1, r.s - 1) .. repl .. l:sub(r.e + 1)
        end
        local out = table.concat(lines, "\n") .. (final_nl and "\n" or "")
        f = io.open(path, "wb")
        if not f then return nil, "cannot write " .. path end
        f:write(out); f:close()
        disk_cache[path] = nil
        table.insert(written, rel(path, sym.root))
      end
      nplaces = nplaces + #list
      nfiles = nfiles + 1
    end
    table.sort(written); table.sort(edited)
    return { places = nplaces, files = nfiles, written = written, edited = edited }
  end

  -- rename(doc, line, col, new) -> result table, or nil and the reason
  function M.rename(doc, line, col, new)
    local sym, refs = rename_plan(doc, line, col)
    if not sym then return nil, refs end
    local why = refuse(sym, new)
    if why then return nil, why end
    return apply_rename(sym, refs, new)
  end

  -- the F2 prompt: how many places in how many files, and which files are
  -- not open (written to disk: no undo)
  function M.rename_label(sym, refs, nfiles, closed)
    local s = string.format("Rename %s (%d place%s in %d file%s", sym.word, #refs, #refs == 1 and "" or "s",
                            nfiles, nfiles == 1 and "" or "s")
    if #closed > 0 then
      local names = {}
      for i, p in ipairs(closed) do
        if i > 3 then table.insert(names, "..."); break end
        table.insert(names, p)
      end
      s = s .. string.format("; %d not open, written to disk: %s", #closed, table.concat(names, ", "))
    end
    return s .. ") to"
  end

  local function report_rename(sym, res, new)
    local msg = string.format("nasmkit: renamed %s to %s: %d place%s in %d file%s", sym.word, new,
                              res.places, res.places == 1 and "" or "s", res.files, res.files == 1 and "" or "s")
    if #res.edited > 0 then msg = msg .. "; edited, not saved: " .. table.concat(res.edited, ", ") end
    if #res.written > 0 then msg = msg .. "; written: " .. table.concat(res.written, ", ") end
    core.log("%s", msg)
  end

  -- ===========================================================================
  --  Search the project with apps/seek
  -- ===========================================================================
  local function parse_query(q)
    local opts = { nocase = false, regex = false }
    while true do
      if q:match("^%-i%s+") then opts.nocase = true; q = q:gsub("^%-i%s+", "")
      elseif q:match("^%-E%s+") then opts.regex = true; q = q:gsub("^%-E%s+", "")
      elseif q:match("^re:") then opts.regex = true; q = q:sub(4)
      else break end
    end
    opts.text = q
    return opts
  end
  M.parse_query = parse_query

  -- find_seek(kit, path_env) -> the seek program, or nil and why. In this
  -- order: an installed kit's bin/seek; a checkout's apps/seek/build/seek
  -- (built with tools/nkbuild if its sources are there); seek on the PATH.
  -- (may build: call it from a thread)
  M.path_env = nil                          -- (tests: a PATH to use instead of $PATH)
  function M.find_seek(kit, path_env)
    local tried = {}
    local p = kit .. "/bin/seek"
    if exists(p) then return p end
    table.insert(tried, common.home_encode(p))
    p = kit .. "/apps/seek/build/seek"
    if exists(p) then return p end
    table.insert(tried, common.home_encode(p))
    local build_err
    if system.get_file_info(kit .. "/apps/seek/src") and exists(kit .. "/tools/nkbuild") then
      core.log("nasmkit: building apps/seek for the project search ...")
      local out, rc = nk.run_capture({ kit .. "/tools/nkbuild", kit .. "/apps/seek" }, { cwd = kit })
      if rc == 0 and exists(p) then return p end
      build_err = (tostring(out):gsub("%s+$", ""):match("[^\n]*$"))
      core.log_quiet("nasmkit: building seek failed: %s", out)
    end
    for dir in (path_env or ""):gmatch("[^:]+") do
      p = dir .. "/seek"
      if exists(p) then return p end
    end
    table.insert(tried, "seek on the PATH")
    local why = "nasmkit: seek not found: tried " .. table.concat(tried, ", ")
    if build_err then why = why .. " (building apps/seek failed: " .. build_err .. ")" end
    return nil, why
  end

  -- where the match is in a line: first, last (columns), or nil
  local function match_cols(text, opts)
    if opts.regex then
      local ok, re = pcall(regex.compile, opts.text, opts.nocase and "i" or "")
      if ok and re then
        local s, e = regex.cmatch(re, text, 1)
        if s then return s, e - 1 end
      end
      return nil
    end
    local hay, needle = text, opts.text
    if opts.nocase then hay, needle = hay:lower(), needle:lower() end
    local s, e = hay:find(needle, 1, true)
    return s, e
  end

  -- search(query, root) -> { files = { { path, hits = { { line, text } } } }, count }, or nil, error
  -- (call from a thread)
  function M.search(query, root)
    local opts = parse_query(query)
    if opts.text == "" then return nil, "nothing to search for" end
    local seek, why = M.find_seek(nk.root(), M.path_env or os.getenv("PATH"))
    if not seek then return nil, why end
    local cmd = { seek }
    if opts.regex then table.insert(cmd, "-E") end
    if opts.nocase then table.insert(cmd, "-i") end
    table.insert(cmd, "--")
    table.insert(cmd, opts.text)
    table.insert(cmd, root)
    local out, rc = nk.run_capture(cmd, { cwd = root, stdout_only = true })   -- (a pipe: no colors)
    if rc == nil then return nil, "nasmkit: cannot run " .. seek .. ": " .. tostring(out) end
    -- seek: 0 found, 1 nothing found, 2 an error (its message on stderr);
    -- anything else (126/127: the shell could not start it) is an error too
    if rc ~= 0 and rc ~= 1 and not (rc == 2 and out ~= "") then   -- (2 with results: some files unreadable)
      local err = nk.run_capture(cmd, { cwd = root })
      err = tostring(err):gsub("%s+$", "")
      err = err:gsub("^[^\n]-: %d+: exec: ", "")                 -- (the wrapping shell's prefix)
      if rc == 126 or rc == 127 then
        return nil, string.format("nasmkit: cannot run %s (exit %d): %s", seek, rc, err)
      end
      if err == "" then err = string.format("%s failed (exit %d)", seek, rc) end
      return nil, err
    end
    local by, order, count = {}, {}, 0
    for l in out:gmatch("[^\n]+") do
      local path, n, text = l:match("^(.-):(%d+):(.*)$")
      if path then
        if not by[path] then by[path] = { path = path, hits = {} }; table.insert(order, by[path]) end
        table.insert(by[path].hits, { line = tonumber(n), text = text })
        count = count + 1
      end
    end
    table.sort(order, function(a, b) return rel(a.path, root) < rel(b.path, root) end)
    for _, f in ipairs(order) do table.sort(f.hits, function(a, b) return a.line < b.line end) end
    return { files = order, count = count, opts = opts }
  end

  -- the project of the current file (with an nkproject), else the one
  -- searched last (when a panel has the focus), else Lite XL's project
  local last_root
  local function search_root()
    local v = core.active_view
    local d = v and v.doc
    if d and d.abs_filename then
      local r = nk.project_root_of(d.abs_filename)
      if system.get_file_info(r .. PATHSEP .. "nkproject") then return r end
    elseif last_root then
      return last_root
    end
    if core.root_project then return core.root_project().path end
    return core.project_dir
  end

  local function show_search(query, root)
    last_root = root
    local res, err = M.search(query, root)
    if not res then
      nk.show_panel("nasmkit search", "search " .. query .. ": " .. tostring(err))
      return
    end
    local rows, text = {}, {}
    table.insert(text, string.format("search %s in %s: %d line%s in %d file%s (double-click or Enter: go there)",
                                     string.format("%q", query), common.home_encode(root), res.count, res.count == 1 and "" or "s",
                                     #res.files, #res.files == 1 and "" or "s"))
    local shown = 0
    for _, f in ipairs(res.files) do
      if shown >= C.search_max then break end
      table.insert(text, rel(f.path, root))
      for _, h in ipairs(f.hits) do
        if shown >= C.search_max then break end
        table.insert(text, string.format("%6d: %s", h.line, h.text))
        rows[#text] = { path = f.path, line = h.line }
        shown = shown + 1
      end
    end
    if shown < res.count then table.insert(text, string.format("(only the first %d shown)", shown)) end
    nk.show_panel("nasmkit search", table.concat(text, "\n"), function(n)
      local r = rows[n]
      if not r then return end
      nk.jump_to(r.path, r.line)
      local d = core.active_view.doc
      if d and d.lines[r.line] then
        local s, e = match_cols(d.lines[r.line]:gsub("\n$", ""), res.opts)
        if s then d:set_selection(r.line, e + 1, r.line, s) end
      end
    end)
    return res
  end
  M.show_search = show_search

  -- ===========================================================================
  --  Commands and keys
  -- ===========================================================================
  local function caret()
    local v = core.active_view
    local d = v and v.doc
    if not (d and d.abs_filename and is_source(d)) then
      core.error("nasmkit: put the caret on a name in a .asm or .inc file")
      return nil
    end
    local line, col = d:get_selection()
    -- the caret just after a word counts as on it
    local text = d.lines[line] or ""
    if not text:sub(col, col):match("[%w_%.%?@%$#~]") and col > 1 then col = col - 1 end
    return d, line, col
  end

  command.add(nil, {
    ["nasmkit:find-references"] = function()
      local d, line, col = caret()
      if d then show_references(d, line, col) end
    end,

    ["nasmkit:rename-symbol"] = function()
      local d, line, col = caret()
      if not d then return end
      local sym, refs, nfiles, closed = rename_plan(d, line, col)
      if not sym then core.error("nasmkit: %s", refs); return end
      core.command_view:enter(M.rename_label(sym, refs, nfiles, closed), {
        text = sym.word,
        select_text = true,
        validate = function(new)
          local why = refuse(sym, new)
          if why then core.error("nasmkit: %s", why); return false end
          return true
        end,
        submit = function(new)
          local res, err = apply_rename(sym, refs, new)
          if not res then core.error("nasmkit: %s", err) else report_rename(sym, res, new) end
        end,
      })
    end,

    ["nasmkit:search-project"] = function()
      local root = search_root()
      local v = core.active_view
      local init = ""
      if v and v.doc and v:is(DocView) then
        local l1, c1, l2, c2 = v.doc:get_selection(true)
        if l1 == l2 and c1 ~= c2 then init = v.doc:get_text(l1, c1, l2, c2) end
      end
      core.command_view:enter("Search " .. common.home_encode(root) .. " (-i: any case, re: a regular expression)", {
        text = init,
        select_text = true,
        submit = function(q)
          core.add_thread(function() show_search(q, root) end)
        end,
      })
    end,
  })

  keymap.add {
    ["shift+f12"]  = "nasmkit:find-references",
    ["f2"]         = "nasmkit:rename-symbol",
    ["ctrl+alt+g"] = "nasmkit:search-project",
  }

  M.symbol_at = symbol_at
  M.rename_plan = rename_plan
  M.search_root = search_root
  M.draw_tip = draw_tip
  return M
end
