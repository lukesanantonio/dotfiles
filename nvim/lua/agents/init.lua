-- Kick off background coding agents from a selection, and list their sessions.
--
-- Backend interface (see agents/backends/claude.lua):
--   name: string
--   models(): string[]
--   efforts(): string[]|nil              nil hides the effort control
--   spawn(task: AgentTask, cb(err?, id?))
--   list(cb(err?, sessions?: AgentSession[]))
--   is_finished(session): boolean
--   attach_cmd(id): string[]             run in a snacks terminal
--   stop(id, cb?) / remove(id, cb?)
--   transcript(session): string[]        markdown lines for the preview
local registry = require('agents.registry')
local prompt = require('agents.prompt')

---@class AgentTask
---@field name string
---@field prompt string
---@field system_prompt string
---@field model string
---@field effort? string
---@field cwd string

local M = {}

M.config = {
  backend = 'claude',
  poll_ms = 5000,
}

M.backends = {
  claude = require('agents.backends.claude'),
}

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = 'Agents' })
end

function M.backend()
  return M.backends[M.config.backend]
end

-- Completion watcher: polls only while sessions launched from this nvim are still busy
local watching = {} ---@type table<string, true>
local timer

local function poll()
  if next(watching) == nil then
    if timer then
      timer:stop()
      timer:close()
      timer = nil
    end
    return
  end
  local backend = M.backend()
  backend.list(function(err, sessions)
    if err then
      return
    end
    local seen = {}
    for _, s in ipairs(sessions) do
      seen[s.id] = true
    end
    -- Stop watching sessions the backend no longer lists (deleted elsewhere)
    for id in pairs(watching) do
      local rec = registry.get(id)
      if not seen[id] and (not rec or os.time() * 1000 - rec.started > 60000) then
        watching[id] = nil
      end
    end
    for _, s in ipairs(sessions) do
      if watching[s.id] and backend.is_finished(s) then
        watching[s.id] = nil
        registry.update(s.id, { finished = true })
        local verb = (s.status == 'idle' or s.status == 'done') and 'finished' or ('is ' .. s.status)
        notify(('%s %s\n<leader>al to review'):format(s.name, verb))
      end
    end
  end)
end

local function watch(id)
  watching[id] = true
  if not timer then
    timer = vim.uv.new_timer()
    timer:start(M.config.poll_ms, M.config.poll_ms, vim.schedule_wrap(poll))
  end
end

function M.kick(line1, line2)
  local ctx = require('copy_context').copy(line1, line2)
  if ctx.abs_path == '' then
    notify('Buffer has no file; save it first', vim.log.levels.WARN)
    return
  end
  local backend = M.backend()

  require('agents.launcher').open(ctx, backend, function(choice)
    local task = {
      name = prompt.name(ctx, choice.request),
      prompt = prompt.user_prompt(ctx, choice.request),
      system_prompt = prompt.system_prompt(ctx),
      model = choice.model,
      effort = choice.effort,
      cwd = ctx.root,
    }
    notify(('Launching %s (%s)…'):format(task.name, choice.model))
    backend.spawn(task, function(err, id)
      if err then
        notify('Launch failed:\n' .. err, vim.log.levels.ERROR)
        return
      end
      registry.add({
        id = id,
        backend = backend.name,
        name = task.name,
        file = ctx.file,
        abs_path = ctx.abs_path,
        start_line = ctx.start_line,
        end_line = ctx.end_line,
        cwd = ctx.root,
        request = choice.request,
        model = choice.model,
        effort = choice.effort,
        started = os.time() * 1000,
      })
      notify(('Started %s · %s'):format(id, task.name))
      watch(id)
    end)
  end)
end

function M.sessions()
  require('agents.sessions').open(M.backend())
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend('force', M.config, opts or {})

  vim.api.nvim_create_user_command('AgentKick', function(o)
    M.kick(o.line1, o.line2)
  end, { range = true, desc = 'Copy context and kick off a background agent' })

  vim.api.nvim_create_user_command('AgentSessions', M.sessions, { desc = 'List agent sessions' })

  -- Resume watching sessions this machine launched that never reported back
  for id, rec in pairs(registry.all()) do
    if not rec.finished then
      watch(id)
    end
  end
end

return M
