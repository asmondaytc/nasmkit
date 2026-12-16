-- mod-version:3
-- listing_test.lua - the machine-code column (Ctrl+Alt+L) and the macro
-- expansion panel (Ctrl+Alt+E) of editor/lite-xl/nasmkit/listing.lua, on
-- tests/nklist/small.asm (a copy in $NK_TMP, so it can be edited) and on
-- the seek and httpd projects.
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each.
local core = require "core"
local command = require "core.command"
local keymap = require "core.keymap"
local config = require "core.config"
local DocView = require "core.docview"
local ROOT = os.getenv("NK_ROOT")
local TMP = os.getenv("NK_TMP") or "/tmp"

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(os.getenv("NK_TEST_RESULT"), "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""):gsub("\n", "\\n"), "\n"); f:flush()
  end
  local ok, err = pcall(function()
    local nk = require("plugins.nasmkit").nk
    local L = nk.modules.listing
    check("loaded", type(L) == "table" and L.column_text ~= nil, type(L))
    check("keys", keymap.map["ctrl+alt+l"] and keymap.map["ctrl+alt+l"][1] == "nasmkit:toggle-machine-code"
          and keymap.map["ctrl+alt+e"] and keymap.map["ctrl+alt+e"][1] == "nasmkit:expand-macro")
    check("palette", command.map["nasmkit:toggle-machine-code"] ~= nil and command.map["nasmkit:expand-macro"] ~= nil)

    -- a copy of the small program
    os.execute("mkdir -p '" .. TMP .. "'")
    local src = TMP .. "/small.asm"
    local inp = io.open(ROOT .. "/tests/nklist/small.asm"); local text = inp:read("a"); inp:close()
    local out = io.open(src, "w"); out:write(text); out:close()
    local doc = core.open_doc(src)
    core.root_view:open_doc(doc)
    local dv = core.active_view
    coroutine.yield(0.1)

    -- wait until DOC has a listing for its present text (draws trigger it)
    local function wait_fresh(d, view)
      for _ = 1, 300 do
        if view then view:draw() end
        if L.fresh(d) and not L.busy(d) then return true end
        coroutine.yield(0.05)
      end
      return false
    end
    -- what the view draws, as a table line -> text in the column
    local function drawn(view)
      local seen = {}
      local real = renderer.draw_text
      local cur
      local dl = DocView.draw_line_text
      renderer.draw_text = function(font, s, x, y, color, ...)
        if color == require("core.style").comment and s:match("^%S*%x%x%x%x  ") then seen[s] = true end
        return real(font, s, x, y, color, ...)
      end
      local okd, e = pcall(view.draw, view)
      renderer.draw_text = real
      if not okd then error(e) end
      return seen
    end
    local function line_of(d, pat)
      for n, t in ipairs(d.lines) do if t:find(pat, 1, true) then return n end end
    end

    check("off-by-default", config.plugins.nasmkit.machine_code == false)
    command.perform("nasmkit:toggle-machine-code")
    check("toggle-on", config.plugins.nasmkit.machine_code == true)
    check("listing-made", wait_fresh(doc, dv), "no listing")
    local l = L.fresh(doc)
    local function col(pat)
      local n = line_of(doc, pat)
      local s = n and l.lines[n]
      return s and L.column_text(s, doc.lines[n]) or ("nothing for " .. pat)
    end
    -- known encodings at known offsets (objdump agrees: tests/checks/nklist.sh)
    check("column-mov", col("mov eax, 60") == "005F  B8 3C 00 00 00", col("mov eax, 60"))
    check("column-syscall", col("    syscall") == "0066  0F 05", col("    syscall"))
    check("column-xor", col("xor edi, edi") == "0064  31 FF", col("xor edi, edi"))
    check("column-macro", col("print \"sum") == "0040  print: 31 bytes (+9 in .rodata)", col("print \"sum"))
    check("column-proc", col("proc add2") == "0000  proc: 16 bytes", col("proc add2"))
    check("column-if", col(".if rax") == "0018  .if: 6 bytes", col(".if rax"))
    check("column-data", col("greeting:") == ".data+0000  68 69 0A", col("greeting:"))
    check("column-dq", col("table:") == ".data+0003  01 00 00 00 00 00 00 00 \u{2026} (24 bytes)", col("table:"))
    check("column-times", col("pad:") == ".data+001B  00 00 00 00", col("pad:"))
    check("column-res", col("scratch:") == ".bss+0000  16 bytes reserved", col("scratch:"))
    check("column-none", l.lines[line_of(doc, "section .text")] == nil and l.lines[1] == nil)
    -- the view really draws them, right of the text
    local seen = drawn(dv)
    check("drawn", seen["0010  48 8B 45 F8"] and seen["0000  proc: 16 bytes"] and seen[".data+0000  68 69 0A"], (function()
      local t = {}; for k in pairs(seen) do table.insert(t, k) end; return table.concat(t, " | ") end)())

    -- the status bar: the proc at the caret
    doc:set_selection(line_of(doc, "add rax, [b]"), 1)
    check("status-proc", L.caret_note(doc) == "nasmkit: machine code: proc add2 = 35 bytes", L.caret_note(doc))
    doc:set_selection(line_of(doc, "mov eax, 60"), 1)
    check("status-line", L.caret_note(doc) == "nasmkit: machine code: line 30 = 5 bytes", L.caret_note(doc))
    doc:set_selection(line_of(doc, "print \"sum"), 1)
    check("status-macro-line", L.caret_note(doc) == "nasmkit: machine code: line 29 = 31 bytes (+9 in .rodata)", L.caret_note(doc))

    -- Ctrl+Alt+E on the print line
    local function panel_text()
      for _, v in ipairs(core.root_view.root_node:get_children()) do
        if v.get_name and v:get_name() == "nasmkit expansion" then return table.concat(v.doc.lines) end
      end
    end
    local function expand_at(n)
      core.set_active_view(dv)
      doc:set_selection(n, 1)
      command.perform("nasmkit:expand-macro")
      for _ = 1, 200 do
        local t = panel_text()
        if t and t:find(":" .. n .. ":", 1, true) then return t end
        coroutine.yield(0.05)
      end
      return panel_text() or "no panel"
    end
    local p = expand_at(line_of(doc, "print \"sum"))
    check("expand-print-head", p:find("small.asm:29: print \"sum=%d\\n\", rbx   (macro, 31 bytes in .text, 9 in .rodata)", 1, true), p)
    check("expand-print-rows", p:find("%.text +00000040  53 +push rbx\n")
          and p:find("%.text +00000041  6A 01 +push 1\n")
          and p:find("%.rodata +00000000  73 75 6D 3D 25 64 5C 6E 00 +%.%.@%d+%.s: db \"sum=%%d\\n\", 0\n")
          and p:find("%.text +00000056  E8 %?%? %?%? %?%? %?%? +call nk_vfprint\n")
          and p:find("%.text +0000005B  48 83 C4 08 +add rsp, 8 %* %(3 %- 2%)"), p)
    p = expand_at(line_of(doc, "invoke add2"))
    check("expand-nested", p:find("call add2", 1, true) and p:find("pop rsi", 1, true), p)
    p = expand_at(line_of(doc, ".if rax"))
    check("expand-if", p:find("cmp rax, 5", 1, true) and p:find("48 83 F8 05", 1, true) and p:find("7E 03", 1, true), p)
    p = expand_at(line_of(doc, "proc add2"))
    check("expand-proc", p:find("add2:", 1, true) and p:find("55 +push rbp") and p:find("mov %[rbp %- 16%], rsi"), p)
    p = expand_at(line_of(doc, "mov eax, 60"))
    check("expand-plain", p:find("%.text +0000005F  B8 3C 00 00 00 +mov eax, 60"), p)
    p = expand_at(line_of(doc, "section .bss"))
    check("expand-nothing", p:find("no machine code", 1, true), p)

    -- an edit hides the column until the file is saved, then it comes back
    core.set_active_view(dv)
    local mov = line_of(doc, "mov eax, 60")
    doc:insert(mov, 1, "    nop\n")
    check("stale-hidden", L.fresh(doc) == nil and next(drawn(dv)) == nil, "still shown")
    check("stale-status", L.caret_note(doc) == "nasmkit: machine code: save to update", L.caret_note(doc))
    doc:undo()
    check("undo-fresh-again", L.fresh(doc) ~= nil, "not fresh after undo")
    doc:insert(mov, 1, "    nop\n")
    -- Ctrl+Alt+E on unsaved text assembles the editor's text
    p = expand_at(mov)
    check("expand-unsaved", p:find("%.text +0000005F  90 +nop"), p)
    doc:save()
    check("saved-relisted", wait_fresh(doc, dv), "no new listing")
    l = L.fresh(doc)
    check("after-save", col("mov eax, 60") == "0060  B8 3C 00 00 00" and col("    nop") == "005F  90",
          col("mov eax, 60") .. " / " .. col("    nop"))
    -- a line that does not assemble: no column, a message
    doc:insert(mov, 1, "    mov eax, nosuchlabel\n")
    doc:save()
    for _ = 1, 200 do dv:draw(); local x = L.listing(doc); if x and x.failed and not L.busy(doc) then break end; coroutine.yield(0.05) end
    local x = L.listing(doc)
    check("error-reported", x and x.failed and x.failed:find("^small%.asm:%d+: error: .*nosuchlabel") and L.fresh(doc) == nil, x and x.failed)

    -- a real program in a project: seek
    local seek = core.open_doc(ROOT .. "/apps/seek/src/seek.asm")
    core.root_view:open_doc(seek)
    local sv = core.active_view
    check("seek-listed", wait_fresh(seek, sv), "no listing for seek.asm")
    local sl = L.fresh(seek)
    local n_sys, bad_sys, n_proc = 0, 0, 0
    for n, t in ipairs(seek.lines) do
      local s = sl.lines[n]
      if t:match("^%s*syscall%s*$") then
        n_sys = n_sys + 1
        if not (s and s.bytes == "0F05" and s.size == 2) then bad_sys = bad_sys + 1 end
      end
      if t:match("^%s*proc%s") and s and s.kind == "macro" then n_proc = n_proc + 1 end
    end
    check("seek-procs", n_proc >= 10, n_proc .. " procs")
    -- the column agrees with nklist on the command line
    local cli = nk.run_capture({ "python3", "-I", ROOT .. "/tools/nklist", ROOT .. "/apps/seek/src/seek.asm" }, { stdout_only = true })
    local agree, total = 0, 0
    for num, off in cli:gmatch("\n? *(%d+)  %.text +(%x+)  ") do
      total = total + 1
      local s = sl.lines[tonumber(num)]
      if s and s.section == ".text" and s.offset == tonumber(off, 16) then agree = agree + 1 end
    end
    check("seek-agrees-with-nklist", total > 100 and agree == total, agree .. "/" .. total)
    local pl = line_of(seek, "proc out_put")
    seek:set_selection(pl + 2, 1)
    check("seek-status", (L.caret_note(seek) or ""):match("^nasmkit: machine code: proc out_put = %d+ bytes$"), L.caret_note(seek))

    -- a project with an include folder: httpd
    local hd = core.open_doc(ROOT .. "/apps/httpd/src/serve.asm")
    core.root_view:open_doc(hd)
    check("project-include-dir", wait_fresh(hd, core.active_view), (L.listing(hd) or {}).failed or "no listing")
    command.perform("nasmkit:toggle-machine-code")
    check("toggle-off", config.plugins.nasmkit.machine_code == false and next(drawn(core.active_view)) == nil)
  end)
  if not ok then check("listing-error", false, err) end
  f:close()
  os.exit(0)
end)
