-- mod-version:3
-- =============================================================================
--  nasmkit.lua - NASM build / run / debug workflow for Lite XL       (nasmkit)
-- =============================================================================
--  Install: symlink into ~/.config/lite-xl/plugins/  (see README)
--
--    F7          nasmkit:build          assemble + link the current .asm file
--    F5          nasmkit:run            build, then run it in a terminal
--    F9          nasmkit:debug-edb      build, then open it in edb
--    Shift+F9    nasmkit:debug-gdb      build, then gdb -tui in a terminal
--    Ctrl+F7     nasmkit:show-log       open the last build's full output
--    Ctrl+Alt+N  nasmkit:new-program    new .asm file from a template
--
--  On a failed build the cursor jumps to the first error line.
--  Settings (put in ~/.config/lite-xl/init.lua to override):
--    config.plugins.nasmkit.root     = "/path/to/nasmkit"
--    config.plugins.nasmkit.terminal = { "xfce4-terminal", "-x" }
-- =============================================================================
local core    = require "core"
local command = require "core.command"
local keymap  = require "core.keymap"
local config  = require "core.config"
local common  = require "core.common"
local syntax  = require "core.syntax"

config.plugins.nasmkit = common.merge({
  root     = os.getenv("HOME") .. "/development/nasmkit",
  terminal = { "xfce4-terminal", "-x" },   -- command prefix; program follows
}, config.plugins.nasmkit)

local function cfg() return config.plugins.nasmkit end

-- ---------------------------------------------------------------- syntax ---
-- Treat .inc files as x86 assembly too (the bundled plugin only knows .asm/.s)
core.add_thread(function()
  pcall(require, "plugins.language_assembly_x86")
  for _, s in ipairs(syntax.items) do
    if s.name == "x86 Assembly" then
      table.insert(s.files, "%.inc$")
      table.insert(s.files, "%.mac$")
    end
  end
end)

-- --------------------------------------------------------------- helpers ---
local log_path = USERDIR .. PATHSEP .. "nasmkit_last_build.log"
local busy = false
local children = {}          -- keep detached processes referenced

local function current_asm()
  local view = core.active_view
  local doc = view and view.doc
  if not (doc and doc.abs_filename) then
    core.error("nasmkit: current view is not a saved file")
    return nil
  end
  if not doc.abs_filename:match("%.asm$") then
    core.error("nasmkit: %s is not a .asm file", common.basename(doc.abs_filename))
    return nil
  end
  return doc
end

local function save_all_dirty()
  for _, doc in ipairs(core.docs) do
    if doc.abs_filename and doc:is_dirty() then doc:save() end
  end
end

local function shell_quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function launch(cmd, cwd)
  local ok, proc = pcall(process.start, cmd, { cwd = cwd, detach = true })
  if not ok then
    core.error("nasmkit: could not start %s: %s", cmd[1], tostring(proc))
    return
  end
  table.insert(children, proc)
  -- forget finished ones
  for i = #children, 1, -1 do
    if not children[i]:running() then table.remove(children, i) end
  end
end

local function in_terminal(shell_cmd, cwd)
  local cmd = {}
  for _, a in ipairs(cfg().terminal) do table.insert(cmd, a) end
  table.insert(cmd, "sh")
  table.insert(cmd, "-c")
  table.insert(cmd, shell_cmd)
  launch(cmd, cwd)
end

local function jump_to_first_error(output)
  -- "file.asm:12: error: ..." or "...: fatal: ..." (warnings are skipped)
  for file, line, kind in output:gmatch("([^%s:]+%.%a+):(%d+): (%a+):") do
    if kind == "error" or kind == "fatal" then
      local ok, doc = pcall(core.open_doc, file)
      if ok then
        local dv = core.root_view:open_doc(doc)
        local l = tonumber(line)
        doc:set_selection(l, 1)
        dv:scroll_to_line(l, true, true)
        return
      end
    end
  end
end

-- Build the current file; calls on_ok(binary, dir) when it succeeds.
local function build(on_ok)
  if busy then core.warn("nasmkit: a build is already running"); return end
  local doc = current_asm()
  if not doc then return end
  save_all_dirty()

  local src = doc.abs_filename
  local dir = common.dirname(src)
  local nkbuild = cfg().root .. "/tools/nkbuild"
  busy = true
  core.log_quiet("nasmkit: building %s", common.basename(src))

  core.add_thread(function()
    local ok, proc = pcall(process.start, { nkbuild, src },
                           { cwd = dir, stderr = process.REDIRECT_STDOUT })
    if not ok then
      busy = false
      core.error("nasmkit: cannot run %s (%s)", nkbuild, tostring(proc))
      return
    end
    local chunks = {}
    while true do
      local s = proc:read_stdout()
      if s and #s > 0 then
        table.insert(chunks, s)
      elseif not proc:running() then
        local rest = proc:read_stdout()
        if rest and #rest > 0 then table.insert(chunks, rest) else break end
      else
        coroutine.yield(0.05)
      end
    end
    local output = table.concat(chunks)
    local rc = proc:returncode()
    busy = false

    local f = io.open(log_path, "w")
    if f then f:write(output); f:close() end

    if rc == 0 then
      local bin = output:match("built: ([^\n]+)")
      core.log("nasmkit: built %s", bin or "?")
      if on_ok and bin then on_ok(bin, dir) end
    else
      local first = output:match("[^\n]*error:[^\n]*") or output:match("[^\n]*fatal:[^\n]*")
                 or output:match("[^\n]*undefined reference[^\n]*")
      if not first then             -- last line that is not an echoed command
        for line in output:gmatch("[^\n]+") do
          if not line:match("^%+ ") then first = line end
        end
      end
      first = first or ("exit code " .. tostring(rc))
      core.error("nasmkit: build failed: %s  (Ctrl+F7 for full log)", first)
      jump_to_first_error(output)
    end
  end)
end

-- -------------------------------------------------------------- commands ---
command.add(nil, {
  ["nasmkit:build"] = function() build() end,

  ["nasmkit:run"] = function()
    build(function(bin, dir)
      in_terminal(shell_quote(bin) ..
        '; rc=$?; printf "\\n[exit code %d] press Enter to close " "$rc"; read _',
        dir)
    end)
  end,

  ["nasmkit:debug-edb"] = function()
    build(function(bin, dir) launch({ "edb", "--run", bin }, dir) end)
  end,

  ["nasmkit:debug-gdb"] = function()
    build(function(bin, dir)
      in_terminal("gdb -q -tui " .. shell_quote(bin), dir)
    end)
  end,

  ["nasmkit:new-program"] = function()
    local nknew = cfg().root .. "/tools/nknew"
    -- template list from "nknew --list":  name  description
    local templates = {}
    local p = process.start({ nknew, "--list" })
    p:wait(process.WAIT_INFINITE)
    for line in (p:read_stdout() or ""):gmatch("[^\n]+") do
      local name, info = line:match("^(%S+)%s+(.*)$")
      if name then table.insert(templates, { text = name, info = info }) end
    end

    core.command_view:enter("Template", {
      suggest = function(text)
        local res = {}
        for _, t in ipairs(templates) do
          if t.text:find(text, 1, true) then table.insert(res, t) end
        end
        return res
      end,
      validate = function(text, item) return item ~= nil end,
      submit = function(_, item)
        local base = (core.root_project and core.root_project().path) or core.project_dir
        core.command_view:enter("New " .. item.text .. " program (path)", {
          text = base .. PATHSEP,
          submit = function(path)
            if not path:match("^/") then path = base .. PATHSEP .. path end
            local is_project = item.text == "project"
            if is_project then
              path = path:gsub("/+$", "")
            elseif not path:match("%.asm$") then
              path = path .. ".asm"
            end
            local proc = process.start({ nknew, item.text, path },
                                       { stderr = process.REDIRECT_STDOUT })
            proc:wait(process.WAIT_INFINITE)
            local out = proc:read_stdout() or ""
            if proc:returncode() == 0 then
              local open = is_project and (path .. "/src/main.asm") or path
              core.root_view:open_doc(core.open_doc(open))
              core.log("nasmkit: created %s", path)
            else
              core.error("nasmkit: %s", (out:gsub("\n$", "")))
            end
          end,
        })
      end,
    })
  end,

  ["nasmkit:show-log"] = function()
    local ok, doc = pcall(core.open_doc, log_path)
    if ok then core.root_view:open_doc(doc)
    else core.error("nasmkit: no build log yet") end
  end,
})

keymap.add {
  ["f7"]       = "nasmkit:build",
  ["f5"]       = "nasmkit:run",
  ["f9"]       = "nasmkit:debug-edb",
  ["shift+f9"] = "nasmkit:debug-gdb",
  ["ctrl+f7"]  = "nasmkit:show-log",
  ["ctrl+alt+n"] = "nasmkit:new-program",
}
