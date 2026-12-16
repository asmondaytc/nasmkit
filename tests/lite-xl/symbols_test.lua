-- mod-version:3
-- symbols_test.lua - editor/lite-xl/nasmkit/symbols.lua: hover (numbers,
-- Struct.field, registers through nklint --state, labels/procs, macros; the
-- box drawn near the mouse), find references, rename, project search.
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each.
local core = require "core"
local command = require "core.command"
local keymap = require "core.keymap"
local ROOT = os.getenv("NK_ROOT")
local TMP = os.getenv("NK_TMP")

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(os.getenv("NK_TEST_RESULT"), "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""):gsub("\n", "\\n"), "\n"); f:flush()
  end
  local function line_with(doc, text, from)
    for n = from or 1, #doc.lines do
      local c = doc.lines[n]:find(text, 1, true)
      if c then return n, c end
    end
  end
  local function slurp(path)
    local h = io.open(path, "rb"); if not h then return "" end
    local s = h:read("a"); h:close(); return s
  end
  local function spit(path, text)
    local h = io.open(path, "wb"); h:write(text); h:close()
  end
  local function join(t) return table.concat(t or {}, " | ") end

  local ok, err = pcall(function()
    local nk = require("plugins.nasmkit").nk
    local M = nk.modules.symbols
    check("loaded", type(M) == "table" and type(M.hover) == "function", type(M))
    local function bound(key, cmd)
      for _, c in ipairs(keymap.map[key] or {}) do if c == cmd then return true end end
    end
    check("keys", bound("shift+f12", "nasmkit:find-references") and bound("f2", "nasmkit:rename-symbol")
                  and bound("ctrl+alt+g", "nasmkit:search-project")
                  and not bound("ctrl+alt+f", "nasmkit:search-project"), "")

    -- a copy of apps/todo to work on (references, rename, search)
    nk.run_capture({ "rm", "-rf", TMP })
    nk.run_capture({ "mkdir", "-p", TMP })
    nk.run_capture({ "cp", "-r", ROOT .. "/apps/todo", TMP .. "/todo" })
    nk.run_capture({ "rm", "-rf", TMP .. "/todo/build" })
    local P = TMP .. "/todo"
    -- strings and comments that name list_toggle must survive a rename
    spit(P .. "/src/ui.asm", slurp(P .. "/src/ui.asm")
         .. "\nsection .data\nlt_name: db \"list_toggle\", 0    ; list_toggle in a comment\n")

    -- ---- hover ----------------------------------------------------------------
    local H = P .. "/src/hover.inc"     -- (.inc: not built with the program)
    spit(H, table.concat({
      "%include \"fmt.inc\"",                       -- 1
      "%include \"todo.inc\"",                      -- 2
      "section .text",                              -- 3
      "global _start, after",                       -- 4
      "_start:",                                    -- 5
      "    mov rbx, 123",                           -- 6
      "    mov rcx, 0x7b",                          -- 7
      "    print \"x\"",                            -- 8
      "    mov rax, rcx",                           -- 9
      "    mov rdx, rbx",                           -- 10
      "    mov rsi, 0b1111011",                     -- 11
      "    mov rdi, 'A'",                           -- 12
      "    mov r8, 1_000",                          -- 13
      "    mov r9, -5",                             -- 14
      "    mov r10, [r12 + Item.done]",             -- 15
      "    mov r11, [r12 + NkBuf.len]",             -- 16
      "after:",                                     -- 17
      "    mov eax, ebx",                           -- 18
      "    invoke list_add, rbx, r12",              -- 19
      "    jmp after",                              -- 20
      "    mov rax, 7bh   ; 123 in a comment",      -- 21
      "    mov rax, Item_size",                     -- 22
      "", }, "\n"))
    local hd = core.open_doc(H)
    local hv = core.root_view:open_doc(hd)
    coroutine.yield(0.2)
    local function hover(n, text, off)
      local _, c = line_with(hd, text, n)
      return M.hover(hd, n, c + (off or 0)) or {}
    end
    local h = hover(6, "123")
    check("hover-decimal", h[1] == "123" and h[2] == "hex 0x7b" and h[3] == "binary 0b111_1011"
                           and h[4] == "char '{'", join(h))
    h = hover(7, "0x7b", 2)
    check("hover-hex", h[1] == "123" and h[2] == "hex 0x7b", join(h))
    h = hover(11, "0b11")
    check("hover-binary", h[1] == "123", join(h))
    h = hover(12, "'A'", 1)
    check("hover-char", h[1] == "65" and h[2] == "hex 0x41" and h[4] == "char 'A'", join(h))
    h = hover(13, "1_000")
    check("hover-underscores", h[1] == "1000" and h[2] == "hex 0x3e8" and h[3] == "binary 0b11_1110_1000", join(h))
    h = hover(14, "5")
    check("hover-negative", h[1] == "-5 (signed 64-bit)" and h[2] == "18446744073709551611 (unsigned 64-bit)"
                            and h[3] == "hex 0xfffffffffffffffb", join(h))
    h = hover(21, "7bh")
    check("hover-suffix-h", h[1] == "123", join(h))
    h = hover(21, "123")
    check("hover-not-in-comment", #h == 0, join(h))
    h = hover(15, "Item.done", 6)
    check("hover-struct-field", h[1] == "Item.done: offset 8 (0x8), size 8"
          and h[2] == "in struc Item (16 bytes), include/todo.inc:15", join(h))
    h = hover(16, "NkBuf.len", 7)
    check("hover-kit-struct-field", h[1] == "NkBuf.len: offset 8 (0x8), size 8"
          and (h[2] or ""):find("in struc NkBuf (24 bytes), include/buf.inc:", 1, true), join(h))
    h = hover(22, "Item_size")
    check("hover-struc-size", h[1] == "struc Item: 16 bytes, 2 fields" and (h[2] or ""):find("%.text%s+offset 0, size 8"), join(h))
    h = hover(9, "rcx")
    check("hover-register-changed", h[1] == "rcx: changed by `print` on line 8", join(h))
    h = hover(10, "rbx")
    check("hover-register-yours", h[1] == "rbx: your value, set on line 6", join(h))
    h = hover(18, "ebx")
    check("hover-register-after-label", h[1] == "ebx (part of rbx): nothing known (after the label after, line 17 (reached from elsewhere))", join(h))
    h = hover(19, "list_add", 2)
    check("hover-proc", h[1] == "proc list_add(text, len)" and h[2] == "src/list.asm:20: proc list_add, text, len", join(h))
    h = hover(20, "after", 1)
    check("hover-label", h[1] == "label after" and h[2] == "src/hover.inc:17: after:", join(h))
    h = hover(8, "print", 1)
    local syn = nk.docs()["print"].syntax
    check("hover-macro", h[1] and syn:sub(1, #h[1]) == h[1] and h[1]:find("^print"), join(h) .. " / " .. tostring(syn))

    -- the box: rest the mouse on a word, it is drawn; move, it is gone
    core.set_active_view(hv)
    local ln = 9
    local _, c = line_with(hd, "rcx", ln)
    hv:scroll_to_line(ln, false, true)
    coroutine.yield(0.2)
    local x, y = hv:get_line_screen_position(ln, c + 1)
    y = y + hv:get_line_height() // 2
    hv:on_mouse_moved(x, y, 0, 0)
    local t0 = system.get_time()
    while not M.last_drawn and system.get_time() - t0 < 5 do core.redraw = true; coroutine.yield(0.1) end
    check("hover-box-shown", join(M.tip()) == "rcx: changed by `print` on line 8", join(M.tip()))
    check("hover-box-drawn", join(M.last_drawn) == "rcx: changed by `print` on line 8", join(M.last_drawn))
    hv:on_mouse_moved(x + 40, y + 3 * hv:get_line_height(), 0, 0)
    check("hover-box-hidden", M.tip() == nil, join(M.tip()))
    -- over empty space: nothing
    local ex, ey = hv:get_line_screen_position(#hd.lines, 1)
    hv:on_mouse_moved(ex + 300, ey + 2, 0, 0)
    coroutine.yield(0.9)
    check("hover-nothing-on-blank", M.tip() == nil, join(M.tip()))
    -- a number, through the mouse too
    _, c = line_with(hd, "1_000", 13)
    x, y = hv:get_line_screen_position(13, c + 1)
    hv:on_mouse_moved(x, y + 2, 0, 0)
    t0 = system.get_time()
    while not M.tip() and system.get_time() - t0 < 3 do coroutine.yield(0.1) end
    check("hover-box-number", join(M.tip()):find("^1000 | hex 0x3e8"), join(M.tip()))
    hv:on_mouse_moved(1, 1, 0, 0)

    -- ---- references -------------------------------------------------------------
    local ui = core.open_doc(P .. "/src/ui.asm")
    local uv = core.root_view:open_doc(ui)
    local list = core.open_doc(P .. "/src/list.asm")         -- open in a tab behind ui.asm
    core.root_view:open_doc(list)
    uv = core.root_view:open_doc(ui)
    coroutine.yield(0.2)
    core.set_active_view(uv)
    ln, c = line_with(ui, "invoke list_toggle")
    ui:set_selection(ln, c + 10)
    command.perform("nasmkit:find-references")
    coroutine.yield(0.2)
    local pv
    for _, v in ipairs(core.root_view.root_node:get_children()) do
      if v.panel_name == "nasmkit references" then pv = v end
    end
    local ptext = pv and table.concat(pv.doc.lines) or ""
    check("references-panel", ptext:find("^references to list_toggle: 3 in 3 files")
          and ptext:find("\n%* src/list.asm:108: proc list_toggle, index\n", 1)
          and ptext:find("\n  include/todo.inc:24: extern list_toggle", 1, true)
          and ptext:find("\n  src/ui.asm:" .. ln .. ": invoke list_toggle, qword [sel]", 1, true)
          and not ptext:find("lt_name", 1, true), ptext)
    -- double-click a line: go there
    local pl = line_with(pv.doc, "src/list.asm:108")
    pv.doc:set_selection(pl, 1)
    local px, py = pv:get_line_screen_position(pl)
    pv:on_mouse_pressed("left", px + 2, py + 2, 2)
    coroutine.yield(0.1)
    local ad = core.active_view.doc
    check("references-jump", ad == list and (ad:get_selection()) == 108
          and ad:get_text(ad:get_selection(true)) == "list_toggle",
          tostring(ad and ad.filename) .. " " .. tostring(ad == list) .. " " .. tostring((ad:get_selection())))
    -- a local label: only inside its own proc
    local rl = M.references(list, 45, (list.lines[45]:find(".ret", 1, true)) + 1)
    local lines_ = {}
    for _, r in ipairs(rl) do table.insert(lines_, r.line .. (r.def and "*" or "")) end
    check("references-local-label", join(lines_) == "45 | 68*", join(lines_))
    -- an argument: only inside its proc
    local pa = line_with(list, "read_file qword [path]")
    rl = M.references(list, pa, (list.lines[pa]:find("path", 1, true)))
    lines_ = {}
    for _, r in ipairs(rl) do table.insert(lines_, r.line .. (r.def and "*" or "")) end
    check("references-argument", join(lines_) == "37* | " .. pa, join(lines_))
    -- Struct.field across files
    rl = M.references(list, 64, (list.lines[64]:find("Item.done", 1, true)) + 6)
    local files, where = {}, {}
    for _, r in ipairs(rl) do files[r.path:match("[^/]+$")] = true; table.insert(where, r.path:match("[^/]+$") .. ":" .. r.line) end
    -- list.asm 64 87 111 126-129 139; main.asm 53; ui.asm 86 92; hover.inc 15; todo.inc 15 (the field)
    local def = {}
    for _, r in ipairs(rl) do if r.def then table.insert(def, r.path:match("[^/]+$") .. ":" .. r.line) end end
    check("references-struct-field", #rl == 13 and join(def) == "todo.inc:15" and files["todo.inc"] and files["main.asm"] and files["ui.asm"], join(where))

    -- ---- rename -----------------------------------------------------------------
    local function refused(new)
      return M.refuse(ui, ln, c + 10, new)
    end
    check("rename-refuse-macro", (refused("print") or ""):find("macro"), refused("print"))
    check("rename-refuse-register", (refused("rax") or ""):find("register"), refused("rax"))
    check("rename-refuse-instruction", (refused("mov") or ""):find("instruction"), refused("mov"))
    check("rename-refuse-exists", (refused("list_add") or ""):find("^list_add already exists"), refused("list_add"))
    check("rename-refuse-bad-name", (refused("9lives") or ""):find("not a name"), refused("9lives"))
    check("rename-refuse-kit", (M.refuse(hd, 8, 6, "say") or ""):find("nasmkit macro"), M.refuse(hd, 8, 6, "say"))
    -- the real command: the prompt says how many places in how many files
    core.set_active_view(uv)
    ui:set_selection(ln, c + 10)
    command.perform("nasmkit:rename-symbol")
    local cv = core.command_view
    check("rename-prompt", cv.label == "Rename list_toggle (3 places in 3 files; 1 not open, written to disk: include/todo.inc) to: ", cv.label)
    cv:set_text("list_flip")
    cv:submit()
    coroutine.yield(0.2)
    local uitext = table.concat(ui.lines)
    local inc = slurp(P .. "/include/todo.inc")
    check("rename-open-doc", uitext:find("invoke list_flip, qword [sel]", 1, true) and ui:is_dirty(), "")
    check("rename-open-doc-other-tab", table.concat(list.lines):find("proc list_flip, index", 1, true), "")
    check("rename-closed-file-written", inc:find("extern list_flip              ; list_toggle(index)", 1, true), inc)
    check("rename-strings-comments-kept", uitext:find('lt_name: db "list_toggle", 0    ; list_toggle in a comment', 1, true), "")
    -- undo per file
    ui:undo()
    check("rename-undo", table.concat(ui.lines):find("invoke list_toggle, qword [sel]", 1, true)
          and not table.concat(ui.lines):find("list_flip", 1, true), "")
    ui:redo()
    check("rename-redo", table.concat(ui.lines):find("invoke list_flip", 1, true), "")
    -- it still builds, with the new name
    ui:save(); list:save()
    local out, rc = nk.run_capture({ ROOT .. "/tools/nkbuild", P }, { cwd = P })
    check("rename-builds", rc == 0, out)
    local syms = nk.run_capture({ "nm", P .. "/build/todo" }, { stdout_only = true })
    check("rename-symbol-in-binary", syms:find(" list_flip\n", 1, true) and not syms:find("list_toggle", 1, true), "")
    -- a local label: needs a dot, changes only its proc
    local r1, e1 = M.rename(list, 45, (list.lines[45]:find(".ret", 1, true)) + 1, "out")
    check("rename-local-needs-dot", r1 == nil and e1:find("dot"), e1)
    r1, e1 = M.rename(list, 45, (list.lines[45]:find(".ret", 1, true)) + 1, ".done_load")
    check("rename-local-label", r1 and r1.places == 2 and list.lines[68] == ".done_load:\n" and list.lines[96] == ".ret:\n",
          tostring(e1) .. " " .. list.lines[68])
    -- an argument: only inside its proc; not the name of a label
    local al = line_with(list, "proc list_flip, index")
    local acol = list.lines[al]:find("index", 1, true)
    r1, e1 = M.rename(list, al, acol, "items")
    check("rename-argument-refused", r1 == nil and e1:find("^items already exists"), e1)
    r1, e1 = M.rename(list, al, acol, "which")
    check("rename-argument", r1 and r1.places == 2 and list.lines[al] == "proc list_flip, which\n"
          and list.lines[al + 1]:find("qword [which]", 1, true)
          and table.concat(list.lines):find("proc list_delete, index", 1, true), tostring(e1))

    -- ---- search -----------------------------------------------------------------
    core.set_active_view(uv)
    local function search(q)
      command.perform("nasmkit:search-project")
      core.command_view:set_text(q)
      core.command_view:submit()
      local sv
      local t1 = system.get_time()
      while system.get_time() - t1 < 60 do
        coroutine.yield(0.2)
        for _, v in ipairs(core.root_view.root_node:get_children()) do
          if v.panel_name == "nasmkit search" then sv = v end
        end
        if sv and sv.doc.lines[1]:find("search " .. string.format("%q", q), 1, true) == 1 then break end
      end
      return sv, sv and table.concat(sv.doc.lines) or ""
    end
    local sv, stext = search("list_add")
    check("search-plain", stext:find('search "list_add" in ' .. P .. ": 7 lines in 5 files", 1, true) == 1
          and stext:find("\ninclude/todo.inc\n%s+22: extern list_add")
          and stext:find("\nsrc/list.asm\n%s+19: ; list_add%(text, len%)")
          and stext:find("\n%s+63:%s+invoke list_add, rbx, r12\nsrc/main.asm\n"), stext)
    local _, stext2 = search("-i LIST_ADD")
    check("search-ignore-case", stext2:find(": 7 lines in 5 files", 1, true), stext2)
    local _, stext3 = search("re:list_(add|swap)\\b")
    check("search-regex", stext3:find(": 12 lines in 5 files", 1, true) and stext3:find("proc list_swap, a, b", 1, true), stext3)
    -- double-click a result: the file, the line, the match selected
    sv = search("-i ITEM.DONE")
    local sl = line_with(sv.doc, "mov [rax + Item.done]")
    sv.doc:set_selection(sl, 1)
    local sx, sy = sv:get_line_screen_position(sl)
    sv:on_mouse_pressed("left", sx + 2, sy + 2, 2)
    coroutine.yield(0.1)
    ad = core.active_view.doc
    check("search-jump-selects", ad == list and ad:get_text(ad:get_selection(true)) == "Item.done"
          and ad.lines[(ad:get_selection())]:find("mov [rax + Item.done]", 1, true), tostring(ad and ad.filename))
    local _, stext4 = search("no_such_text_anywhere_42")
    check("search-nothing", stext4:find(": 0 lines in 0 files", 1, true), stext4)

    -- ---- seek: where it is found; a missing seek is an error, not 0 results ----
    local K1, K2, K3 = TMP .. "/kit1", TMP .. "/kit2", TMP .. "/kit3"
    nk.run_capture({ "mkdir", "-p", K1, K2 .. "/bin", K3 .. "/bin" })
    spit(K2 .. "/bin/seek", "#!/bin/sh\necho '/fake/fake.asm:7:hit from the fake seek'\n")
    nk.run_capture({ "chmod", "+x", K2 .. "/bin/seek" })
    spit(K3 .. "/bin/seek", "not a program\n")             -- (not executable: exit 126)
    local sp, swhy = M.find_seek(K1, "")
    check("seek-not-found", sp == nil and (swhy or ""):find("^nasmkit: seek not found: tried ")
          and swhy:find("kit1/bin/seek", 1, true) and swhy:find("seek on the PATH", 1, true), swhy)
    sp = M.find_seek(K1, "/nonexistent:" .. K2 .. "/bin")
    check("seek-on-path", sp == K2 .. "/bin/seek", sp)
    sp = M.find_seek(K2, "")
    check("seek-kit-bin-first", sp == K2 .. "/bin/seek", sp)
    sp = M.find_seek(ROOT, "")
    check("seek-checkout", sp == ROOT .. "/apps/seek/build/seek", sp)
    local C = require("core.config").plugins.nasmkit
    local real_root = C.root
    local ok2, e2 = pcall(function()
      M.path_env = ""
      C.root = K1
      local r, why = M.search("list_add", P)
      check("seek-missing-is-error", r == nil and (why or ""):find("^nasmkit: seek not found"), tostring(why))
      M.show_search("list_add", P)
      local pv2
      for _, v in ipairs(core.root_view.root_node:get_children()) do
        if v.panel_name == "nasmkit search" then pv2 = v end
      end
      local t2 = pv2 and table.concat(pv2.doc.lines) or ""
      check("seek-missing-panel", t2:find("seek not found", 1, true) and not t2:find("0 lines", 1, true), t2)
      C.root = K2
      r, why = M.search("list_add", P)
      check("seek-kit-bin-used", r and r.count == 1 and r.files[1].path == "/fake/fake.asm"
            and r.files[1].hits[1].text == "hit from the fake seek", tostring(why))
      C.root = K3
      r, why = M.search("list_add", P)
      check("seek-cannot-start-is-error", r == nil and (why or ""):find("exit 126", 1, true), tostring(why))
    end)
    C.root = real_root
    M.path_env = nil
    if not ok2 then check("seek-error", false, e2) end

    -- ---- no nkproject: rename and references stay inside the program ------------
    -- (the review: renaming buffer in one standalone program changed two others)
    local L = TMP .. "/loose"
    nk.run_capture({ "mkdir", "-p", L .. "/sub", L .. "/lib" })
    local function prog(msg)
      return table.concat({
        "%include \"nasmkit.inc\"", "section .bss", "buffer: resb 64", "section .text", "global _start",
        "_start:", "    lea rdi, [buffer]", "    mov byte [buffer], '" .. msg .. "'", "    exit 0", "" }, "\n")
    end
    spit(L .. "/one.asm", prog("1"))
    spit(L .. "/two.asm", prog("2"))
    spit(L .. "/sub/three.asm", prog("3"))
    local two0, three0 = slurp(L .. "/two.asm"), slurp(L .. "/sub/three.asm")
    local one = core.open_doc(L .. "/one.asm")
    core.root_view:open_doc(one)
    coroutine.yield(0.1)
    local bl, bc = line_with(one, "buffer]")
    local refs1 = M.references(one, bl, bc)
    local rf = {}
    for _, r in ipairs(refs1 or {}) do rf[r.path] = true end
    check("loose-references-one-file", refs1 and #refs1 == 3 and rf[L .. "/one.asm"]
          and not rf[L .. "/two.asm"] and not rf[L .. "/sub/three.asm"], #(refs1 or {}))
    local sym, rrefs, rn, closed = M.rename_plan(one, bl, bc)
    check("loose-rename-label", M.rename_label(sym, rrefs, rn, closed) == "Rename buffer (3 places in 1 file) to",
          M.rename_label(sym, rrefs, rn, closed))
    local rr, re_ = M.rename(one, bl, bc, "inbuf")
    check("loose-rename-own-file", rr and rr.places == 3 and rr.files == 1
          and table.concat(one.lines):find("lea rdi, [inbuf]", 1, true), tostring(re_))
    check("loose-rename-others-untouched", slurp(L .. "/two.asm") == two0 and slurp(L .. "/sub/three.asm") == three0, "")
    -- an existing name in another program does not block the rename
    check("loose-refuse-ignores-others", M.refuse(one, bl, bc, "buffer") == nil, M.refuse(one, bl, bc, "buffer"))

    -- %include: the rename reaches the included files (at any depth), and the
    -- other programs using the include that defines the name; not the rest
    spit(L .. "/main.asm", table.concat({
      "%include \"nasmkit.inc\"", "%include \"lib/util.inc\"", "section .text", "global _start",
      "_start:", "    call bump", "    call bump", "    exit 0", "" }, "\n"))
    spit(L .. "/lib/util.inc", "%include \"deep.inc\"\n")                -- (next to util.inc)
    spit(L .. "/lib/deep.inc", "section .data\ncounter: dq 0\nsection .text\nbump:\n    inc qword [counter]\n    ret\n")
    spit(L .. "/user.asm", "%include \"lib/util.inc\"\nsection .text\nglobal go\ngo:\n    call bump\n    ret\n")
    spit(L .. "/other.asm", "section .text\nbump:\n    ret\nglobal x\nx:\n    call bump\n    ret\n")
    local other0 = slurp(L .. "/other.asm")
    local cl = M.include_closure(L .. "/main.asm")
    local names = {}
    for _, p in ipairs(cl) do table.insert(names, (p:gsub("^" .. L:gsub("%p", "%%%0") .. "/", ""))) end
    check("include-closure", join(names) == "main.asm | lib/util.inc | lib/deep.inc", join(names))
    local md = core.open_doc(L .. "/main.asm")
    core.root_view:open_doc(md)
    coroutine.yield(0.1)
    local ml, mc = line_with(md, "bump")
    sym, rrefs, rn, closed = M.rename_plan(md, ml, mc + 1)
    local lab = sym and M.rename_label(sym, rrefs, rn, closed) or tostring(rrefs)
    check("include-rename-label", lab == "Rename bump (4 places in 3 files; 2 not open, written to disk: lib/deep.inc, user.asm) to", lab)
    rr, re_ = M.rename(md, ml, mc + 1, "step")
    check("include-rename", rr and rr.places == 4 and rr.files == 3, tostring(re_))
    check("include-rename-included-written", slurp(L .. "/lib/deep.inc"):find("\nstep:\n", 1, true)
          and slurp(L .. "/user.asm"):find("call step", 1, true), slurp(L .. "/lib/deep.inc"))
    check("include-rename-open-doc", table.concat(md.lines):find("call step\n    call step", 1, true), "")
    check("include-rename-other-untouched", slurp(L .. "/other.asm") == other0, "")
  end)
  if not ok then check("symbols-error", false, err) end
  f:close()
  os.exit(0)
end)
