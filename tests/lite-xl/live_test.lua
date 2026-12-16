-- mod-version:3
-- live_test.lua - the live.lua feature file: nklint as you type. A clobbered
-- register typed into an unsaved buffer gets its yellow mark, fixing it
-- takes the mark away, a build's marks in another file stay, a build of
-- the file takes over its warnings, toggling off clears the live marks.
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each; the
-- small programs are written into $NK_TMP.
local core    = require "core"
local command = require "core.command"
local config  = require "core.config"

local TMP = os.getenv("NK_TMP")

local function write(path, text)
  local f = assert(io.open(path, "w")); f:write(text); f:close()
end

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(os.getenv("NK_TEST_RESULT"), "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""):gsub("\n", "\\n"), "\n"); f:flush()
  end
  local function wait_for(pred, secs)
    local t = system.get_time()
    while not pred() and system.get_time() - t < secs do coroutine.yield(0.05) end
    return pred()
  end
  local ok, err = pcall(function()
    local plugin = require "plugins.nasmkit"
    local nk = plugin.nk
    local live = nk.modules.live
    check("loaded", type(live) == "table" and config.plugins.nasmkit.live_lint == true
          and config.plugins.nasmkit.live_lint_delay == 0.7, type(live))
    os.execute("mkdir -p '" .. TMP .. "'")

    local function live_marks(file)
      local n = 0
      for _, d in ipairs(plugin.diagnostics()) do
        if d.live and (file == nil or d.file == file) then n = n + 1 end
      end
      return n
    end
    local function warning_at(file, line)
      for _, d in ipairs(plugin.line_diagnostics(file, line) or {}) do
        if d.severity == "warning" then return d end
      end
    end

    -- ---- a build's error in another file --------------------------------------
    local other = TMP .. "/other.asm"
    write(other, '%include "io.inc"\nsection .text\nglobal _start\n_start:\n    mov rax, rbx, rcx\n    sys_exit 0\n')
    local od = core.open_doc(other)
    core.root_view:open_doc(od)
    command.perform("nasmkit:build")
    wait_for(function() return plugin.line_diagnostics(other, 5) ~= nil end, 30)
    local oe = plugin.line_diagnostics(other, 5)
    check("build-error", oe and oe[1].severity == "error", oe and oe[1].msg)

    -- ---- type the classic bug into an unsaved buffer ---------------------------
    local prog = TMP .. "/prog.asm"
    write(prog, '%include "io.inc"\n\nsection .text\nglobal _start\n\n_start:\n    sys_exit 0\n')
    local doc = core.open_doc(prog)
    core.root_view:open_doc(doc)
    coroutine.yield(0.3)
    local runs0 = live.runs()
    check("no-run-when-unchanged", live.runs() == runs0 and not live.busy(doc), live.runs())
    doc:set_selection(7, 1)
    for _, l in ipairs({ "    mov rax, 6\n", "    imul rax, rax, 7\n", '    print_lit "6 * 7 = "\n',
                         "    print_udec rax\n" }) do
      doc:text_input(l)
      coroutine.yield(0.1)                -- typing: no check until it stops
    end
    -- lines 7-10 now; the read of rax is on line 10
    local t0 = system.get_time()
    wait_for(function() return warning_at(prog, 10) ~= nil end, 3)
    local w = warning_at(prog, 10)
    local secs = system.get_time() - t0
    check("mark-appears", w and w.live and doc:is_dirty() and secs < 2
          and w.msg:find("rax is read here, but `print_lit` on line 9 changed it", 1, true),
          (w and w.msg or "none") .. string.format(" after %.2f s", secs))
    check("one-run-for-the-typing", live.runs() - runs0 == 1, live.runs() - runs0)
    local oe2 = plugin.line_diagnostics(other, 5)
    check("other-file-kept", oe2 and oe2[1].severity == "error", "gone")

    -- F4 goes to it
    doc:set_selection(1, 1)
    command.perform("nasmkit:next-diagnostic")
    -- (the first diagnostic in order is other.asm's error; F4 again: ours)
    if core.active_view.doc ~= doc then command.perform("nasmkit:next-diagnostic") end
    check("f4", core.active_view.doc == doc and (doc:get_selection()) == 10,
          tostring(core.active_view.doc and core.active_view.doc.filename) .. ":" .. (core.active_view.doc:get_selection()))

    -- the mark follows an inserted line, before the next check replaces it
    doc:set_selection(1, 1)
    doc:text_input("; a comment\n")
    check("mark-follows", warning_at(prog, 11) ~= nil and warning_at(prog, 10) == nil, "moved?")
    wait_for(function() return not live.busy(doc) end, 3)
    check("rechecked", warning_at(prog, 11) ~= nil and live_marks(prog) == 1, live_marks(prog))

    -- ---- fix it: the mark goes -------------------------------------------------
    -- (lines 8-11 now: keep the value in rbx)
    doc:set_selection(8, 5, 8, #doc.lines[8])
    doc:text_input("mov rbx, 6")
    doc:set_selection(9, 5, 9, #doc.lines[9])
    doc:text_input("imul rbx, rbx, 7")
    doc:set_selection(11, 5, 11, #doc.lines[11])
    doc:text_input("print_udec rbx")
    wait_for(function() return live_marks(prog) == 0 and not live.busy(doc) end, 3)
    check("mark-goes", live_marks(prog) == 0 and warning_at(prog, 11) == nil, live_marks(prog))
    check("other-file-still-kept", plugin.line_diagnostics(other, 5) ~= nil, "gone")

    -- ---- a newer edit supersedes a check that is running ------------------------
    local function bug_again()                           -- rax kept across print_lit (line 11)
      doc:set_selection(8, 5, 8, #doc.lines[8])
      doc:text_input("mov rax, 6")
      doc:set_selection(11, 5, 11, #doc.lines[11])
      doc:text_input("print_udec rax")
    end
    local before = live.runs()
    bug_again()
    wait_for(function() return live.runs() > before end, 3)
    doc:set_selection(11, 5, 11, #doc.lines[11])
    doc:text_input("print_udec rbx")                     -- fixed while it may still run
    local seen = 0                                       -- the old result never shows
    wait_for(function() seen = math.max(seen, live_marks(prog)); return not live.busy(doc) end, 5)
    check("superseded", live_marks(prog) == 0 and seen == 0 and live.runs() - before == 2,
          live_marks(prog) .. " seen " .. seen .. " runs " .. (live.runs() - before))

    -- ---- unchanged: nothing runs ------------------------------------------------
    local r = live.runs()
    coroutine.yield(1.5)
    check("idle", live.runs() == r, live.runs() - r)

    -- ---- a build of the file reports nklint itself: no live marks, no doubles ----
    bug_again()
    wait_for(function() return live_marks(prog) == 1 and not live.busy(doc) end, 3)
    check("bug-again", live_marks(prog) == 1 and warning_at(prog, 11) ~= nil, live_marks(prog))
    core.root_view:open_doc(doc)
    command.perform("nasmkit:build")                     -- saves, builds, lints
    wait_for(function() return live_marks(prog) == 0 end, 30)
    local list = plugin.line_diagnostics(prog, 11) or {}
    check("build-takes-over", live_marks(prog) == 0 and #list == 1 and not list[1].live
          and list[1].msg:find("[nklint]", 1, true), #list .. " " .. (list[1] and list[1].msg or ""))
    -- an edit: the build's nklint warning is replaced, not doubled
    doc:set_selection(1, 1)
    doc:text_input("; again\n")
    wait_for(function() return live_marks(prog) == 1 and not live.busy(doc) end, 3)
    list = plugin.line_diagnostics(prog, 12) or {}
    check("live-replaces-build", #list == 1 and list[1].live, #list)

    -- ---- toggle off: the live marks go, typing runs nothing ---------------------
    command.perform("nasmkit:toggle-live-lint")
    check("off-clears", config.plugins.nasmkit.live_lint == false and live_marks() == 0, live_marks())
    r = live.runs()
    doc:text_input("; more\n")
    coroutine.yield(1.5)
    check("off-no-run", live.runs() == r and live_marks() == 0, live.runs() - r)
    command.perform("nasmkit:toggle-live-lint")
    wait_for(function() return live_marks(prog) == 1 and not live.busy(doc) end, 3)
    check("on-again", config.plugins.nasmkit.live_lint == true and live_marks(prog) == 1, live_marks(prog))

    -- ---- not for other files ----------------------------------------------------
    write(TMP .. "/notes.txt", "x\n")
    local td = core.open_doc(TMP .. "/notes.txt")
    r = live.runs()
    td:insert(1, 1, "mov rcx, 5\n")
    coroutine.yield(1.2)
    check("only-asm", live.runs() == r and not live.busy(td), live.runs() - r)

    check("command", command.map["nasmkit:toggle-live-lint"] ~= nil)
  end)
  if not ok then check("live-error", false, err) end
  f:close()
  os.exit(0)
end)
