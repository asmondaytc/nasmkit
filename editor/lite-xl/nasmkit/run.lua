-- =============================================================================
--  run.lua - tests and program output in the editor        (nasmkit, Lite XL)
-- =============================================================================
--    F6             nasmkit:run-tests           the tests of this file / project
--                                               (tools/nktest, like `nk test`)
--    Shift+F6       nasmkit:run-test-at-caret   only the testcase the caret is in
--    Ctrl+F5        nasmkit:run-in-panel        build, run, output in a panel
--    Ctrl+Shift+F5  nasmkit:toggle-run-on-save  run the program after each
--                                               successful build on save
--    nasmkit:set-run-arguments                  the arguments for Ctrl+F5
--    nasmkit:stop-program                       stop the program in the panel
--
--  Tests: the output goes into the panel "nasmkit tests"; every failed check
--  becomes an error mark at its line ("expect_eq rax, 5: left 4, right 5"),
--  a crashed or timed-out test one at its testcase line; F4 walks them.
--  Double-click (or Enter on) a FAIL line: go to that test; on a
--  "file:line: failed" line: go to that check.
--  Settings:
--    config.plugins.nasmkit.run_args      = ""    arguments (shell syntax)
--    config.plugins.nasmkit.panel_timeout = 10    seconds before Ctrl+F5's
--                                                 program is stopped (0: never)
--    config.plugins.nasmkit.run_on_save   = false
-- =============================================================================
local core    = require "core"
local command = require "core.command"
local keymap  = require "core.keymap"
local common  = require "core.common"
local style   = require "core.style"
local Doc     = require "core.doc"

return function(nk)
  local cfg = nk.cfg
  local c = cfg()
  if c.run_args == nil then c.run_args = "" end
  if c.panel_timeout == nil then c.panel_timeout = 10 end
  if c.run_on_save == nil then c.run_on_save = false end

  local TESTS, OUTPUT = "nasmkit tests", "nasmkit output"
  local MAX_OUTPUT = 512 * 1024      -- bytes of program output shown in the panel

  local function strip_ansi(s)
    return (s:gsub("\27%[[%d;?]*[%a]", ""):gsub("\r\n", "\n"))
  end

  local function read_lines(path)
    local f = io.open(path, "r")
    if not f then return {} end
    local t = {}
    for l in f:lines() do table.insert(t, l) end
    f:close()
    return t
  end

  -- the line of `testcase "NAME"` in FILE (or nil)
  local function testcase_line(file, name)
    for n, l in ipairs(read_lines(file)) do
      if l:match('^%s*testcase%s+"(.-)"') == name then return n end
    end
  end

  -- the name of the testcase the caret is in (nil if it is in none)
  local function testcase_at(doc, line)
    for n = line, 1, -1 do
      local l = doc.lines[n] or ""
      local name = l:match('^%s*testcase%s+"(.-)"')
      if name then return name end
      if n < line and l:match("^%s*endtest%f[%W]") then return nil end
    end
  end

  -- the name of a test from its PASS/FAIL line (without the reason)
  local function result_name(text)
    local name = text:match("^%s*FAIL%s%s(.-)%s*$") or text:match("^%s*PASS%s%s(.-)%s*$")
    if not name then return nil end
    name = name:gsub(" %(crashed: see the report above%)$", "")
               :gsub(" %(timed out: .*%)$", "")
    return name
  end

  -- ---- reading nktest's output ---------------------------------------------
  -- Returns: the diagnostics (failed checks, crashed and timed-out tests),
  -- passed, failed, the number of test programs that did not build.
  local function parse_test_output(output, cwd)
    local list, passed, failed, unbuilt = {}, 0, 0, 0
    local file                       -- the test file being run (from "== LABEL")
    local pending                    -- the failed check whose values follow
    local crash                      -- the crash report's first lines
    for text in output:gmatch("[^\n]+") do
      local label = text:match("^== (.+)$")
      local path, line, what = text:match("^(.-):(%d+): failed: (.*)$")
      local key, val = text:match("^    (%a+):%s+(.*)$")
      if label then
        if not label:match("^%d+ test programs?, %d+ failed$") then file = nk.abs_path(label, cwd) end
        pending, crash = nil, nil
      elseif path and path ~= "" then
        pending = { file = nk.abs_path(path, cwd), line = tonumber(line), severity = "error",
                    msg = what, check = what, values = {} }
        table.insert(list, pending)
      elseif pending and (key == "left" or key == "right" or key == "value") then
        table.insert(pending.values, key .. " " .. val:gsub("%s%(0x%x+%)$", ""))
        pending.msg = pending.check .. ": " .. table.concat(pending.values, ", ")
      elseif pending and text:match("^    first difference at byte ") then
        table.insert(pending.values, (text:gsub("^%s+", "")))
        pending.msg = pending.check .. ": " .. table.concat(pending.values, ", ")
      elseif text:match("^%*%*%* crash: ") then
        crash = { what = text:match("^%*%*%* crash: (.*)$") }
        pending = nil
      elseif crash and not crash.at and text:match("^%s+at %S+:%d+") then
        crash.at = text:match("^%s+at (%S+:%d+)")
      elseif text:match("^%s*PASS%s%s") then
        passed = passed + 1; pending, crash = nil, nil
      elseif text:match("^%s*FAIL%s%s") then
        failed = failed + 1
        local name = result_name(text)
        local msg
        if text:match("%(crashed: see the report above%)%s*$") then
          msg = "test \"" .. name .. "\" crashed"
          if crash then
            msg = msg .. ": " .. crash.what .. (crash.at and ("; in " .. crash.at) or "")
          end
        elseif text:match("%(timed out: .*%)%s*$") then
          msg = "test \"" .. name .. "\" timed out (it ran longer than NK_TEST_TIMEOUT seconds, default 10)"
        end
        if msg and file then
          table.insert(list, { file = file, line = testcase_line(file, name) or 1,
                               severity = "error", msg = msg })
        end
        pending, crash = nil, nil
      elseif text:match("^nktest: .* does not build$") then
        unbuilt = unbuilt + 1; pending = nil
      else
        pending = nil
      end
    end
    for _, d in ipairs(list) do d.check, d.values = nil, nil end
    return list, passed, failed, unbuilt
  end

  -- ---- F6 / Shift+F6: run the tests ------------------------------------------
  local tests_busy = false
  local quiet_save = false           -- F6 saving the documents: no run on save
  local tests_cwd                    -- the folder nktest ran in (for the panel)
  local tests_panel_doc

  -- double-click in the tests panel
  local function on_test_line(n, text)
    text = strip_ansi(text)
    local path, line = text:match("^(.-):(%d+): failed: ")
    if path and path ~= "" then nk.open_at(nk.abs_path(path, tests_cwd), tonumber(line)); return end
    local name = result_name(text)
    if not (name and tests_panel_doc) then return end
    for i = n, 1, -1 do
      local label = (tests_panel_doc.lines[i] or ""):match("^== ([^\n]+)")
      if label then
        local file = nk.abs_path(label, tests_cwd)
        nk.open_at(file, testcase_line(file, name) or 1)
        return
      end
    end
  end

  -- what nktest should test for FILE: (target, folder to run in)
  local function test_target(file)
    local dir = common.dirname(file)
    local project = nk.find_project(dir)
    if project then return project, project end
    if file:match("%.asm$") then return common.basename(file), dir end
    return ".", dir
  end

  local function first_error()
    for _, d in ipairs(nk.diagnostics()) do
      if d.severity == "error" and system.get_file_info(d.file) and nk.open_at(d.file, d.line) then return end
    end
  end

  -- run tools/nktest for FILE (only the tests named FILTER if given);
  -- on_done(result) is called at the end (for the tests)
  local function run_tests(file, filter, on_done)
    if tests_busy then core.warn("nasmkit: the tests are already running"); return end
    quiet_save = true                -- (these saves do not start the program)
    local ok, err = pcall(nk.save_all_dirty)
    quiet_save = false
    if not ok then core.error("nasmkit: %s", tostring(err)); return end
    local target, cwd = test_target(file)
    tests_busy, tests_cwd = true, cwd
    local nktest = nk.root() .. "/tools/nktest"
    local cmd = { "sh", "-c", 'exec "$0" "$@" </dev/null', nktest, target }
    if filter then table.insert(cmd, "--"); table.insert(cmd, filter) end
    local header = "$ nktest " .. (target == cwd and "." or target)
                   .. (filter and (" -- " .. nk.shell_quote(filter)) or "")
                   .. "      (in " .. cwd .. ")\n"
    tests_panel_doc = nk.show_panel(TESTS, header, on_test_line)
    core.log_quiet("nasmkit: running the tests of %s", target)
    core.add_thread(function()
      local chunks = {}
      local okp, proc = pcall(process.start, cmd, { cwd = cwd, stderr = process.REDIRECT_STDOUT })
      if not okp then
        tests_busy = false
        core.error("nasmkit: cannot run %s: %s", nktest, tostring(proc))
        return
      end
      while true do
        local s = proc:read_stdout()
        if s and #s > 0 then
          s = strip_ansi(s)
          table.insert(chunks, s)
          nk.append_panel(TESTS, s)
        elseif not proc:running() then
          local rest = proc:read_stdout()
          if rest and #rest > 0 then
            rest = strip_ansi(rest); table.insert(chunks, rest); nk.append_panel(TESTS, rest)
          else break end
        else
          coroutine.yield(0.02)
        end
      end
      tests_busy = false
      local output = table.concat(chunks)
      local list, passed, failed, unbuilt = parse_test_output(output, cwd)
      -- build errors and warnings of the test programs, as F7 shows them
      local blist, assembled = nk.parse_diagnostics(output, cwd)
      for _, d in ipairs(list) do table.insert(blist, d) end
      nk.set_diagnostics(blist, assembled)
      local msg = string.format("nasmkit: tests: %d passed, %d failed", passed, failed)
      if unbuilt > 0 then
        msg = msg .. string.format(", %d test program%s did not build (F4 goes to the errors)",
                                   unbuilt, unbuilt == 1 and "" or "s")
      elseif failed > 0 then
        msg = msg .. "  (F4 goes to them)"
      elseif passed == 0 then
        local why = output:match("nktest: ([^\n]+)") or output:match("no tests to run")
        msg = "nasmkit: tests: none ran" .. (why and (" (" .. why .. ")") or "")
      end
      if failed > 0 or unbuilt > 0 then core.error("%s", msg) else core.log("%s", msg) end
      if unbuilt > 0 then first_error() end
      if on_done then on_done({ passed = passed, failed = failed, unbuilt = unbuilt,
                                output = output, rc = proc:returncode() }) end
    end)
  end

  local function current_file()
    local view = core.active_view
    local doc = view and view.doc
    if not (doc and doc.abs_filename) then
      core.error("nasmkit: current view is not a saved file")
      return nil
    end
    return doc
  end

  -- ---- Ctrl+F5: run a program with its output in a panel ---------------------
  local run_gen = 0                  -- which run the panel belongs to
  local run_proc                     -- the program running in the panel (or nil)

  local function stop_program()
    if run_proc and run_proc:running() then run_proc:terminate(); return true end
    return false
  end

  -- Run BIN (in DIR) with cfg().run_args; output into the panel as it comes.
  -- on_done(rc, text_of_the_panel) for the tests.
  local function run_in_panel(bin, dir, on_done)
    stop_program()                   -- a program still running from before
    run_gen = run_gen + 1
    local gen = run_gen
    local args = cfg().run_args or ""
    local limit = tonumber(cfg().panel_timeout) or 0
    -- sh runs it in the background so that a signal can be told from an
    -- exit (wait gives 128 + the signal) and stopping it stops the program
    local script = "trap 'kill -KILL $p 2>/dev/null; exit 200' TERM\n"
                .. '"$0" ' .. args .. " </dev/null &\np=$!\nwait $p\n"
    local shown = bin
    if bin:sub(1, #dir + 1) == dir .. "/" then shown = "./" .. bin:sub(#dir + 2) end
    nk.show_panel(OUTPUT, "$ " .. shown .. (args ~= "" and (" " .. args) or "")
      .. "      (stdin is /dev/null"
      .. (limit > 0 and string.format("; stopped after %g s", limit) or "") .. ")\n")
    local ok, proc = pcall(process.start, { "sh", "-c", script, bin },
                           { cwd = dir, stderr = process.REDIRECT_STDOUT })
    if not ok then
      nk.append_panel(OUTPUT, "[cannot start it: " .. tostring(proc) .. "]")
      return
    end
    run_proc = proc
    local start = system.get_time()
    core.add_thread(function()
      local shown_bytes, cut, timed_out, last = 0, false, false, "\n"
      local function show(s)
        s = strip_ansi(s)
        if gen ~= run_gen or #s == 0 then return end
        if shown_bytes + #s > MAX_OUTPUT then
          if not cut then
            cut = true
            nk.append_panel(OUTPUT, s:sub(1, MAX_OUTPUT - shown_bytes)
              .. string.format("\n[... output cut: more than %d KB]\n", MAX_OUTPUT // 1024))
            last = "\n"
          end
          return
        end
        shown_bytes = shown_bytes + #s
        nk.append_panel(OUTPUT, s)
        last = s:sub(-1)
      end
      while true do
        local s = proc:read_stdout()
        if s and #s > 0 then
          show(s)
        elseif not proc:running() then
          local rest = proc:read_stdout()
          if rest and #rest > 0 then show(rest) else break end
        else
          if limit > 0 and not timed_out and system.get_time() - start > limit then
            timed_out = true
            proc:terminate()
          end
          coroutine.yield(0.02)
        end
      end
      if run_proc == proc then run_proc = nil end
      local rc = proc:returncode() or -1
      local secs = system.get_time() - start
      local note
      if timed_out then
        note = string.format("[stopped: still running after %g s (panel_timeout)]", limit)
      elseif rc == 200 then
        note = string.format("[stopped after %.3f s]", secs)
      elseif rc > 128 and rc < 128 + 65 then
        local names = { [1] = "SIGHUP", [2] = "SIGINT", [3] = "SIGQUIT", [4] = "SIGILL", [5] = "SIGTRAP",
                        [6] = "SIGABRT", [7] = "SIGBUS", [8] = "SIGFPE", [9] = "SIGKILL", [11] = "SIGSEGV",
                        [13] = "SIGPIPE", [14] = "SIGALRM", [15] = "SIGTERM" }
        note = string.format("[killed by signal %d%s, %.3f s]", rc - 128,
          names[rc - 128] and (" (" .. names[rc - 128] .. ")") or "", secs)
      else
        note = string.format("[exit status %d, %.3f s]", rc, secs)
      end
      if gen == run_gen then
        nk.append_panel(OUTPUT, (last ~= "\n" and "\n" or "") .. note)
        core.log_quiet("nasmkit: %s %s", common.basename(bin), note)
      end
      if on_done then on_done(rc, note) end
    end)
  end

  -- ---- Ctrl+Shift+F5: run after each successful build on save ---------------
  -- The plugin's build on save logs "nasmkit: background build ok: NAME" (or
  -- "... failed") when it ends, after writing the build's output to its log
  -- file; that output says "built: PATH". A save while run on save is on asks
  -- for a run; the end of the build answers it.
  local log_path = USERDIR .. PATHSEP .. "nasmkit_last_build.log"
  local want_run                     -- { dir = } after a save, until its build ends
  local turned_build_on = false      -- run on save switched build on save on

  local log_quiet = core.log_quiet
  core.log_quiet = function(fmt, ...)
    local r = log_quiet(fmt, ...)
    if want_run and fmt == "nasmkit: background build ok: %s" then
      local dir = want_run.dir
      want_run = nil
      local f = io.open(log_path, "r")
      local out = f and f:read("a") or ""
      if f then f:close() end
      local bin = out:match("built: ([^\n]+)")
      if bin and cfg().run_on_save then run_in_panel(nk.abs_path(bin, dir), dir) end
    elseif want_run and fmt == "nasmkit: background build failed: %s" then
      want_run = nil
    end
    return r
  end

  local doc_save = Doc.save
  function Doc:save(...)
    local res = doc_save(self, ...)
    local file = self.abs_filename
    if cfg().run_on_save and cfg().build_on_save and not quiet_save and file
       and (file:match("%.asm$") or file:match("%.inc$")) then
      local dir = common.dirname(file)
      want_run = { dir = nk.find_project(dir) or dir }
    end
    return res
  end


  local function toggle_run_on_save()
    local c = cfg()
    c.run_on_save = not c.run_on_save
    local extra = ""
    if c.run_on_save and not c.build_on_save then
      c.build_on_save, turned_build_on = true, true
      extra = " (build on save is on too)"
    elseif not c.run_on_save and turned_build_on then
      c.build_on_save, turned_build_on = false, false
      extra = " (build on save is off again)"
    end
    if not c.run_on_save then want_run = nil end
    core.log("nasmkit: run on save: %s%s", c.run_on_save and "on" or "off", extra)
  end

  command.add(nil, {
    ["nasmkit:run-tests"] = function()
      local doc = current_file()
      if doc then run_tests(doc.abs_filename) end
    end,
    ["nasmkit:run-test-at-caret"] = function()
      local doc = current_file()
      if not doc then return end
      local name = testcase_at(doc, (doc:get_selection()))
      if not name then core.error("nasmkit: the caret is not in a testcase"); return end
      run_tests(doc.abs_filename, name)
    end,
    ["nasmkit:run-in-panel"] = function()
      nk.build(function(bin, dir) run_in_panel(nk.abs_path(bin, dir), dir) end)
    end,
    ["nasmkit:stop-program"] = function()
      if not stop_program() then core.log("nasmkit: no program is running in the panel") end
    end,
    ["nasmkit:toggle-run-on-save"] = toggle_run_on_save,
    ["nasmkit:set-run-arguments"] = function()
      core.command_view:enter("Run arguments (shell syntax; empty for none)", {
        text = cfg().run_args or "",
        submit = function(text)
          cfg().run_args = text
          core.log("nasmkit: run arguments: %s", text ~= "" and text or "(none)")
        end,
      })
    end,
  })

  keymap.add {
    ["f6"]            = "nasmkit:run-tests",
    ["shift+f6"]      = "nasmkit:run-test-at-caret",
    ["ctrl+f5"]       = "nasmkit:run-in-panel",
    ["ctrl+shift+f5"] = "nasmkit:toggle-run-on-save",
  }

  -- for the tests
  return {
    parse_test_output = parse_test_output, run_tests = run_tests,
    run_in_panel = run_in_panel, testcase_at = testcase_at,
    tests_busy = function() return tests_busy end,
    running = function() return run_proc ~= nil end,
  }
end
