-- mod-version:3
-- toolbox_test.lua - the toolbox the plugin gives its feature files
-- (editor/lite-xl/nasmkit/*.lua): run_capture, panels, the loader.
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each.
-- (Each tests/lite-xl/NAME_test.lua runs in its own headless Lite XL: see
-- tests/run.sh. $NK_TMP is a scratch folder for it.)
local core = require "core"

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(os.getenv("NK_TEST_RESULT"), "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""):gsub("\n", "\\n"), "\n"); f:flush()
  end
  local ok, err = pcall(function()
    local nk = require("plugins.nasmkit").nk
    check("toolbox", type(nk) == "table" and type(nk.run_capture) == "function"
          and type(nk.show_panel) == "function", type(nk))
    -- run_capture: output and exit code, stdin, cwd
    local out, rc = nk.run_capture({ "sh", "-c", "echo hello; echo oops >&2; exit 3" })
    check("run-capture", out == "hello\noops\n" and rc == 3, string.format("%q %s", out, tostring(rc)))
    out, rc = nk.run_capture({ "cat" }, { input = "abc" })
    check("run-capture-input", out == "abc" and rc == 0, string.format("%q %s", out, tostring(rc)))
    out, rc = nk.run_capture({ "sh", "-c", "cat; echo end:$?" })
    check("run-capture-stdin-empty", out == "end:0\n", out)
    out, rc = nk.run_capture({ "pwd" }, { cwd = "/tmp" })
    check("run-capture-cwd", out == "/tmp\n", out)
    out, rc = nk.run_capture({ "/no/such/program" })
    check("run-capture-missing", rc == nil or rc ~= 0, tostring(rc))
    -- a panel: text, reuse, append, double-click calls back
    local got
    local doc, view = nk.show_panel("nasmkit test", "one\ntwo\nthree", function(n, text) got = n .. ":" .. text end)
    coroutine.yield(0.1)
    check("panel-text", #doc.lines == 3 and doc.lines[2] == "two\n" and not doc:is_dirty(), #doc.lines)
    local doc2, view2 = nk.show_panel("nasmkit test", "again")
    check("panel-reused", view2 == view and doc2.lines[1] == "again\n", tostring(view2 == view))
    nk.append_panel("nasmkit test", "\nmore")
    check("panel-append", doc2.lines[2] == "more\n" and not doc2:is_dirty(), #doc2.lines)
    nk.show_panel("nasmkit test", "a\nb\nc", function(n, text) got = n .. ":" .. text end)
    view.doc:set_selection(2, 1)
    local x, y = view:get_line_screen_position(2)
    view:on_mouse_pressed("left", x + 2, y + 2, 2)
    check("panel-double-click", got == "2:b", tostring(got))
    view:on_text_input("x")
    check("panel-read-only", view.doc.lines[1] == "a\n", view.doc.lines[1])
    nk.close_panel("nasmkit test")
    check("panel-closed", core.root_view.root_node:get_node_for_view(view) == nil, "still open")
  end)
  if not ok then check("toolbox-error", false, err) end
  f:close()
  os.exit(0)
end)
