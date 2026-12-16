-- mod-version:3
-- fixes_test.lua - the fixes from the December 2026 review: panels are
-- read-only for every kind of edit and Enter opens a line; F12 finds data
-- labels without a colon and the local label of the caret's scope; F7 on a
-- project's .inc file builds the project; the build-finished hook.
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each.
local core = require "core"
local command = require "core.command"
local common = require "core.common"

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(os.getenv("NK_TEST_RESULT"), "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""):gsub("\n", "\\n"), "\n"); f:flush()
  end
  local tmp = os.getenv("NK_TMP")
  local root = os.getenv("NK_ROOT")
  local ok, err = pcall(function()
    system.mkdir(tmp)
    local nk = require("plugins.nasmkit").nk
    -- ---- panels ------------------------------------------------------------------
    local got
    local doc, view = nk.show_panel("nasmkit fixes", "first\nsecond\nthird", function(n, text) got = n .. ":" .. text end)
    core.set_active_view(view)
    doc:set_selection(2, 3)
    command.perform("doc:newline")
    command.perform("doc:delete-lines")
    command.perform("doc:backspace")
    system.set_clipboard("PASTED")
    command.perform("doc:paste")
    command.perform("doc:undo")
    local text = table.concat(doc.lines)
    check("panel-no-edits", text == "first\nsecond\nthird\n", text)
    doc:set_selection(3, 1)
    got = nil
    command.perform("nasmkit:panel-open-line")
    check("panel-enter-opens", got == "3:third", tostring(got))
    nk.close_panel("nasmkit fixes")
    -- ---- F12: a data label without a colon; a local label in its scope -----------
    local src = tmp .. "/f12.asm"
    local w = io.open(src, "w")
    w:write([[
%include "fmt.inc"
section .data
msg db "hello", 0
section .text
global _start
first:
.loop:
    dec rcx
    jnz .loop
second:
    mov ecx, 3
.loop:
    dec rcx
    jnz .loop
_start:
    print "%s", msg
    sys_exit 0
]])
    w:close()
    local d = core.open_doc(src)
    core.root_view:open_doc(d)
    coroutine.yield(0.1)
    d:set_selection(16, 18)                     -- on "msg" in the print line
    command.perform("nasmkit:goto-definition")
    coroutine.yield(0.1)
    check("f12-db-without-colon", (core.active_view.doc:get_selection()) == 3, (core.active_view.doc:get_selection()))
    core.root_view:open_doc(d)
    d:set_selection(14, 10)                     -- "jnz .loop" under second:
    command.perform("nasmkit:goto-definition")
    coroutine.yield(0.1)
    local line = core.active_view.doc:get_selection()
    check("f12-local-label-scope", line == 12 and core.command_view ~= core.active_view, line)
    -- ---- breakpoints follow edits and are saved -----------------------------------
    core.root_view:open_doc(d)
    d:set_selection(13, 1)                      -- "    dec rcx" under second:
    command.perform("nasmkit:toggle-breakpoint")
    d:set_selection(1, 1)
    d:insert(1, 1, "; one\n; two\n")             -- two lines above it
    local set = nk.breakpoints()[d.abs_filename] or {}
    check("breakpoint-moves-down", set[15] and not set[13], next(set))
    d:remove(4, 1, 5, 1)                        -- a line above it goes
    set = nk.breakpoints()[d.abs_filename] or {}
    check("breakpoint-moves-up", set[14] and not set[15], next(set))
    d:save()
    local saved = io.open(USERDIR .. "/nasmkit_breakpoints.lua"):read("*a")
    check("breakpoints-saved", saved:find(d.abs_filename, 1, true) and saved:find("{ 14 }", 1, true), saved)
    d:remove(14, 1, 15, 1)                      -- its own line deleted: gone
    set = nk.breakpoints()[d.abs_filename] or {}
    check("breakpoint-removed-with-line", next(set) == nil, next(set))
    -- ---- F7 on an .inc of a project; the build hook ------------------------------
    local proj = tmp .. "/proj"
    os.execute(string.format("%s/tools/nknew project %s >/dev/null 2>&1", root, proj))
    local seen
    nk.on_build(function(info) seen = info end)
    local inc = core.open_doc(proj .. "/include/greet.inc")
    core.root_view:open_doc(inc)
    command.perform("nasmkit:build")
    local t0 = system.get_time()
    while not seen and system.get_time() - t0 < 30 do coroutine.yield(0.1) end
    check("f7-inc-builds-project", seen and seen.ok and seen.binary and seen.binary:find("/proj/build/proj$"),
          seen and tostring(seen.binary) or "no build")
    check("build-hook", seen and seen.target and seen.output and seen.output:find("built:"), seen and seen.target)
    -- a lone .inc outside a project: a clear message, no build
    local lone = tmp .. "/lone.inc"
    local lw = io.open(lone, "w"); lw:write("; nothing\n"); lw:close()
    local ldoc = core.open_doc(lone)
    core.root_view:open_doc(ldoc)
    seen = nil
    command.perform("nasmkit:build")
    coroutine.yield(0.5)
    check("f7-lone-inc-refused", seen == nil, seen and seen.target)
  end)
  if not ok then check("fixes-error", false, err) end
  f:close()
  os.exit(0)
end)
