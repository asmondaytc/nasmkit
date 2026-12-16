-- mod-version:3
-- plugin_test.lua - drives the nasmkit Lite XL plugin headless (run.sh):
-- build, go-to-definition, help, outline, autocomplete, breakpoints.
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each.
local core = require "core"
local command = require "core.command"
local ROOT = os.getenv("NK_ROOT")
local OUT = os.getenv("NK_TEST_RESULT")

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(OUT, "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""), "\n"); f:flush()
  end
  local function line_with(doc, text)
    for n, t in ipairs(doc.lines) do if t:find(text, 1, true) then return n, t:find(text, 1, true) end end
  end
  local ok, err = pcall(function()
    local ui = ROOT .. "/apps/todo/src/ui.asm"
    local doc = core.open_doc(ui)
    core.root_view:open_doc(doc)
    coroutine.yield(0.2)
    -- go to definition in another file of the project
    local ln, col = line_with(doc, "invoke list_toggle")
    doc:set_selection(ln, col + 8)
    command.perform("nasmkit:goto-definition")
    coroutine.yield(0.2)
    local d = core.active_view.doc
    check("goto-definition", d.filename:find("list.asm$") and d.lines[(d:get_selection())]:find("proc list_toggle"), d.filename)
    -- a struct field goes to the struc
    core.root_view:open_doc(doc)
    ln, col = line_with(doc, "Item.done")
    doc:set_selection(ln, col + 6)
    command.perform("nasmkit:goto-definition")
    coroutine.yield(0.2)
    d = core.active_view.doc
    check("goto-struct", d.lines[(d:get_selection())]:find("struc Item"), d.filename)
    -- F1 help
    core.root_view:open_doc(doc)
    ln, col = line_with(doc, "    print ")
    doc:set_selection(ln, col + 5)
    command.perform("nasmkit:help")
    coroutine.yield(0.2)
    check("help", core.active_view.doc.filename:find("print%.md$"), core.active_view.doc.filename)
    -- outline
    core.root_view:open_doc(doc)
    command.perform("nasmkit:outline")
    coroutine.yield(0.2)
    local cv = core.command_view
    cv:update_suggestions()
    local found = false
    for _, s in ipairs(cv.suggestions) do if s.text == "ui_run" then found = true end end
    check("outline", found, #cv.suggestions .. " entries")
    cv:exit()
    -- theme and macro highlighting
    local style = require "core.style"
    local bg = style.background
    local want = os.getenv("NK_EXPECT_THEME") ~= "user"
    local is_green = bg[1] == 10 and bg[2] == 11 and bg[3] == 9
    check("theme", is_green == want, string.format("background %d,%d,%d", bg[1], bg[2], bg[3]))
    local syntax = require "core.syntax"
    local x86
    for _, sy in ipairs(syntax.items) do if sy.name == "x86 Assembly" then x86 = sy end end
    check("macro-highlighting", x86 and x86.symbols["proc"] == "keyword2" and x86.symbols["print"] == "keyword2"
          and x86.symbols["if"] == "keyword2" and x86.symbols["mov"] == "keyword")
    if os.getenv("NK_EXPECT_THEME") == "user" then f:close(); os.exit(0) end
    -- autocomplete
    local ac = require "plugins.autocomplete"
    local have = {}
    for _, it in ipairs(ac.map["nasmkit"] and ac.map["nasmkit"].items or {}) do have[it.text] = true end
    check("autocomplete", have["print"] and have[".while"] and have["imul"] and have["map_slot"])
    -- breakpoints
    local bpl = line_with(doc, "invoke list_toggle")       -- a line with code
    doc:set_selection(bpl, 1)
    command.perform("nasmkit:toggle-breakpoint")
    local logged = false
    for _, it in ipairs(core.log_items) do if it.text:find("breakpoint set at ui.asm:" .. bpl, 1, true) then logged = true end end
    check("breakpoint", logged)
    -- build (F7) of a project file
    command.perform("nasmkit:build")
    local t0 = system.get_time()
    local built = false
    while system.get_time() - t0 < 20 and not built do
      for _, it in ipairs(core.log_items) do if it.text:find("nasmkit: built ", 1, true) then built = true end end
      coroutine.yield(0.1)
    end
    check("build", built)
    -- F8 breakpoints as addresses for edb
    command.perform("nasmkit:copy-breakpoint-addresses")
    t0 = system.get_time()
    local addr = false
    while system.get_time() - t0 < 20 and not addr do
      for _, it in ipairs(core.log_items) do
        if it.text:find("edb breakpoint 0x%x+  ui%.asm:" .. bpl .. "  ") then addr = true end
      end
      coroutine.yield(0.1)
    end
    check("edb-addresses", addr and (system.get_clipboard() or ""):match("^0x%x+") ~= nil, system.get_clipboard())
  end)
  if not ok then f:write("error FAIL ", tostring(err), "\n") end
  f:close()
  os.exit(0)
end)
