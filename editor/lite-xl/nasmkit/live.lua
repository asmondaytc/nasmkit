-- =============================================================================
--  live.lua - nklint as you type                           (nasmkit, Lite XL)
-- =============================================================================
--    nasmkit:toggle-live-lint     live lint on / off (no key; command palette)
--
--  In a .asm or .inc file, when you stop typing for live_lint_delay seconds,
--  tools/nklint checks the text as it is in the editor (unsaved too: it gets
--  it on standard input, `nklint --stdin FILE`) and its warnings become
--  yellow marks, like a build's: "rcx is read here, but `print` on line 40
--  changed it". F4 walks them with the build's marks.
--  Each check replaces this file's earlier live warnings and the build's
--  nklint warnings for it; the build's other marks (errors, warnings of nasm,
--  ld, nksizecheck) and those of other files stay. A build that assembles the
--  file reports nklint's warnings itself and its marks replace the live ones.
--  One nklint at a time per file; text typed while it runs is checked again
--  after it (the older result is thrown away). Nothing runs while a file is
--  not changed.
--  Settings:
--    config.plugins.nasmkit.live_lint       = true
--    config.plugins.nasmkit.live_lint_delay = 0.7   seconds after the last key
-- =============================================================================
local core    = require "core"
local command = require "core.command"
local common  = require "core.common"
local Doc     = require "core.doc"

return function(nk)
  local cfg = nk.cfg
  local c = cfg()
  if c.live_lint == nil then c.live_lint = true end
  if c.live_lint_delay == nil then c.live_lint_delay = 0.7 end

  -- doc -> { due = time to check (or nil), running = true while nklint runs }
  local state = setmetatable({}, { __mode = "k" })
  local thread = false
  local runs = 0                     -- nklint runs started (for the tests)
  local broken = false               -- nklint could not run: said once

  local function eligible(doc)
    local f = doc.abs_filename
    return f ~= nil and (f:match("%.asm$") ~= nil or f:match("%.inc$") ~= nil)
  end

  -- every set of sources counts as assembled: set_diagnostics keeps nothing
  -- from before, the list given is the whole new set
  local ALL = setmetatable({}, { __index = function() return true end })

  local function is_nklint(d)
    return d.severity == "warning" and d.msg:match("%[nklint%]%s*$") ~= nil
  end

  -- replace FILE's live warnings (and the build's nklint ones) with LIST
  local function apply(file, list)
    local new = {}
    for _, d in ipairs(nk.diagnostics()) do
      if not (d.file == file and (d.live or is_nklint(d))) then table.insert(new, d) end
    end
    for _, d in ipairs(list) do table.insert(new, d) end
    nk.set_diagnostics(new, ALL)
  end

  -- drop the live warnings (of FILE, or of every file)
  local function drop_live(file)
    local new, gone = {}, false
    for _, d in ipairs(nk.diagnostics()) do
      if d.live and (file == nil or d.file == file) then gone = true else table.insert(new, d) end
    end
    if gone then nk.set_diagnostics(new, ALL) end
  end

  local function is_open(doc)
    for _, d in ipairs(core.docs) do if d == doc then return true end end
    return false
  end

  -- run nklint on DOC's text now (from a thread)
  local function lint(doc)
    local st = state[doc]
    local file = doc.abs_filename
    local id = doc:get_change_id()
    st.running = true
    runs = runs + 1
    local dir = common.dirname(file)
    local out, rc = nk.run_capture({ "python3", "-I", nk.root() .. "/tools/nklint", "--stdin", file },
                                   { input = table.concat(doc.lines), cwd = dir })
    st.running = false
    if rc == nil or rc > 1 then
      if not broken then
        broken = true
        core.error("nasmkit: live lint: nklint did not run (%s)",
                   rc == nil and out or ((out:match("[^\n]+") or "") .. ", exit code " .. rc))
      end
      return
    end
    broken = false
    -- a newer edit (it has asked for its own check), the file closed or renamed,
    -- live lint switched off: this result is out of date
    if doc:get_change_id() ~= id or not is_open(doc) or doc.abs_filename ~= file
       or not cfg().live_lint then return end
    local list = {}
    for _, d in ipairs((nk.parse_diagnostics(out, dir))) do
      if d.file == file and d.severity == "warning" then
        d.source, d.live = file, true   -- (a build that assembles FILE replaces them)
        table.insert(list, d)
      end
    end
    apply(file, list)
  end

  local function start_thread()
    if thread then return end
    thread = true
    core.add_thread(function()
      while true do
        local waiting = false
        local now = system.get_time()
        for doc, st in pairs(state) do
          if st.due and not st.running then
            if now >= st.due then
              st.due, st.running = nil, true
              core.add_thread(function() lint(doc) end)
            else
              waiting = true
            end
          elseif st.due or st.running then
            waiting = true
          end
        end
        if not waiting then break end
        coroutine.yield(0.05)
      end
      thread = false
    end)
  end

  -- ask for a check of DOC after the delay (from now)
  local function schedule(doc, delay)
    if not (cfg().live_lint and eligible(doc)) then return end
    local st = state[doc] or {}
    state[doc] = st
    st.due = system.get_time() + (delay or tonumber(cfg().live_lint_delay) or 0.7)
    start_thread()
  end

  local on_text_change = Doc.on_text_change
  function Doc:on_text_change(kind, ...)
    schedule(self)
    return on_text_change(self, kind, ...)
  end

  local on_close = Doc.on_close
  function Doc:on_close(...)
    -- the marks of unsaved text do not fit the file on the disk
    if self.abs_filename and state[self] then drop_live(self.abs_filename) end
    state[self] = nil
    return on_close(self, ...)
  end

  command.add(nil, {
    ["nasmkit:toggle-live-lint"] = function()
      local conf = cfg()
      conf.live_lint = not conf.live_lint
      if conf.live_lint then
        local view = core.active_view
        if view and view.doc then schedule(view.doc, 0) end
      else
        for _, st in pairs(state) do st.due = nil end
        drop_live()
      end
      core.log("nasmkit: live lint: %s", conf.live_lint and "on" or "off")
    end,
  })

  -- for the tests
  return {
    busy = function(doc)
      local st = state[doc]
      return st ~= nil and (st.due ~= nil or st.running == true)
    end,
    runs = function() return runs end,
    check_now = function(doc) schedule(doc, 0) end,
  }
end
