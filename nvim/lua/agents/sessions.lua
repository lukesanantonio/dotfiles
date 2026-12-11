-- Snacks picker listing agent sessions, with transcript preview and actions
local registry = require('agents.registry')

local M = {}

M.show_all = false
local cache = {} ---@type AgentSession[]

local STATUS = {
  busy = { '●', 'DiagnosticWarn' },
  idle = { '✓', 'DiagnosticOk' },
  done = { '✓', 'DiagnosticOk' },
  stopped = { '■', 'Comment' },
}

local function age(ms)
  local s = os.time() - math.floor(ms / 1000)
  if s < 60 then
    return s .. 's'
  elseif s < 3600 then
    return math.floor(s / 60) .. 'm'
  elseif s < 86400 then
    return math.floor(s / 3600) .. 'h'
  end
  return math.floor(s / 86400) .. 'd'
end

local function build_items()
  local recs = registry.all()
  local items = {}
  for _, s in ipairs(cache) do
    local rec = recs[s.id]
    if M.show_all or rec or s.live then
      table.insert(items, {
        text = table.concat({ s.id, s.name, s.cwd, rec and rec.request or '' }, ' '),
        session = s,
        rec = rec,
      })
    end
  end
  table.sort(items, function(a, b)
    return a.session.started > b.session.started
  end)
  return items
end

-- Fetch sessions asynchronously, then hand them to cb
local function fetch(backend, cb)
  backend.list(function(err, sessions)
    if err then
      vim.notify(err, vim.log.levels.WARN, { title = 'Agents' })
      return
    end
    cache = sessions
    -- Drop records for sessions the backend no longer knows about (e.g. `claude rm` elsewhere)
    if #sessions > 0 then
      local known = {}
      for _, s in ipairs(sessions) do
        known[s.id] = true
      end
      for id, rec in pairs(registry.all()) do
        if not known[id] and os.time() * 1000 - rec.started > 60000 then
          registry.remove(id)
        end
      end
    end
    cb()
  end)
end

local function format(item)
  local s = item.session
  local icon = STATUS[s.status] or { '?', 'DiagnosticInfo' }
  local ret = {
    { icon[1] .. ' ', icon[2] },
    { s.id .. ' ', 'Comment' },
    { item.rec and '★ ' or '  ', 'Special' },
    { s.name ~= '' and s.name or '(unnamed)', item.rec and 'Normal' or 'SnacksPickerComment' },
    { '  ' .. s.status, icon[2] },
    { ' · ' .. age(s.started), 'Comment' },
  }
  if s.kind == 'interactive' then
    table.insert(ret, { ' · tty', 'Comment' })
  end
  table.insert(ret, { ' · ' .. vim.fn.fnamemodify(s.cwd, ':~'), 'Comment' })
  return ret
end

local function preview(ctx, backend)
  local item = ctx.item
  local s, rec = item.session, item.rec
  local lines = { '# ' .. (s.name ~= '' and s.name or s.id), '' }
  table.insert(lines, ('- **id** `%s` · **status** %s · **kind** %s'):format(s.id, s.status, s.kind))
  table.insert(lines, '- **cwd** ' .. vim.fn.fnamemodify(s.cwd, ':~'))
  if rec then
    table.insert(lines, ('- **target** `%s:%d-%d`'):format(rec.file, rec.start_line, rec.end_line))
    table.insert(lines, ('- **model** %s%s'):format(rec.model, rec.effort and (' · **effort** ' .. rec.effort) or ''))
  end
  table.insert(lines, '')
  table.insert(lines, '---')
  vim.list_extend(lines, backend.transcript(s))
  ctx.preview:reset()
  ctx.preview:set_lines(lines)
  ctx.preview:highlight({ ft = 'markdown' })
  -- Follow the tail of the conversation
  vim.schedule(function()
    local win = ctx.preview.win
    if win and win:win_valid() then
      pcall(vim.api.nvim_win_set_cursor, win.win, { #lines, 0 })
    end
  end)
end

---@param backend AgentBackend
function M.open(backend)
  local timer

  local function attach(picker, item)
    if not item then
      return
    end
    local s = item.session
    if s.kind == 'interactive' then
      vim.notify(s.name .. ' is an interactive session in another terminal', vim.log.levels.INFO, { title = 'Agents' })
      return
    end
    picker:close()
    Snacks.terminal(backend.attach_cmd(s.id), {
      cwd = s.cwd,
      win = { position = 'float', width = 0.9, height = 0.9, border = 'rounded', title = ' ' .. s.name .. ' ' },
    })
  end

  -- Interactive sessions belong to another terminal; busy ones are mid-turn
  local function guard(item, action)
    local s = item.session
    if s.kind == 'interactive' then
      vim.notify(("Can't %s %s: it's an interactive session in another terminal"):format(action, s.name),
        vim.log.levels.WARN, { title = 'Agents' })
      return false
    end
    if action == 'delete' and s.status == 'busy' then
      vim.notify(("Can't delete %s while it's running; stop it first (<C-x>)"):format(s.name),
        vim.log.levels.WARN, { title = 'Agents' })
      return false
    end
    return true
  end

  local function act(fn, verb)
    return function(picker, item)
      if not item then
        return
      end
      fn(item.session.id, function(err)
        if err then
          vim.notify(err, vim.log.levels.ERROR, { title = 'Agents' })
        else
          vim.notify(verb .. ' ' .. item.session.name, vim.log.levels.INFO, { title = 'Agents' })
        end
        fetch(backend, function()
          if not picker.closed then
            picker:refresh()
          end
        end)
      end)
    end
  end

  local function start()
    Snacks.picker({
      title = 'Agent sessions',
      finder = build_items,
      format = format,
      preview = function(ctx)
        preview(ctx, backend)
      end,
      layout = { preset = 'default' },
      confirm = attach,
      actions = {
        agent_stop = function(picker, item)
          if item and guard(item, 'stop') then
            act(backend.stop, 'Stopped')(picker, item)
          end
        end,
        agent_remove = function(picker, item)
          if not item or not guard(item, 'delete') then
            return
          end
          vim.ui.select({ 'Yes', 'No' }, { prompt = 'Delete session ' .. item.session.name .. '?' }, function(choice)
            if choice == 'Yes' then
              registry.remove(item.session.id)
              act(backend.remove, 'Removed')(picker, item)
            end
          end)
        end,
        agent_open_file = function(picker, item)
          local rec = item and item.rec
          if not rec then
            return
          end
          picker:close()
          vim.cmd.edit(vim.fn.fnameescape(rec.abs_path))
          pcall(vim.api.nvim_win_set_cursor, 0, { rec.start_line, 0 })
        end,
        agent_toggle_all = function(picker)
          M.show_all = not M.show_all
          picker:refresh()
        end,
        agent_refresh = function(picker)
          fetch(backend, function()
            picker:refresh()
          end)
        end,
      },
      win = {
        input = {
          keys = {
            ['<C-x>'] = { 'agent_stop', mode = { 'n', 'i' }, desc = 'Stop session' },
            ['<C-d>'] = { 'agent_remove', mode = { 'n', 'i' }, desc = 'Delete session' },
            ['<C-o>'] = { 'agent_open_file', mode = { 'n', 'i' }, desc = 'Open target file' },
            ['<C-a>'] = { 'agent_toggle_all', mode = { 'n', 'i' }, desc = 'Toggle finished sessions' },
            ['<C-r>'] = { 'agent_refresh', mode = { 'n', 'i' }, desc = 'Refresh' },
          },
        },
        list = {
          keys = {
            x = 'agent_stop',
            dd = 'agent_remove',
            o = 'agent_open_file',
            a = 'agent_toggle_all',
            r = 'agent_refresh',
          },
        },
      },
      on_show = function(picker)
        timer = vim.uv.new_timer()
        timer:start(3000, 3000, vim.schedule_wrap(function()
          if picker.closed then
            return
          end
          fetch(backend, function()
            if not picker.closed then
              picker:refresh()
            end
          end)
        end))
      end,
      on_close = function()
        if timer then
          timer:stop()
          timer:close()
          timer = nil
        end
      end,
    })
  end

  fetch(backend, start)
end

return M
