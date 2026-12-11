-- Floating form: prompt textarea + model/effort selection, then submit
local registry = require('agents.registry')

local M = {}

local function index_of(list, value)
  for i, v in ipairs(list) do
    if v == value then
      return i
    end
  end
  return 1
end

local function cycle(list, value, step)
  return list[(index_of(list, value) - 1 + step) % #list + 1]
end

---@param ctx table copy_context.capture() result
---@param backend AgentBackend
---@param on_submit fun(choice: {model: string, effort?: string, request: string})
function M.open(ctx, backend, on_submit)
  local models, efforts = backend.models(), backend.efforts()
  local last = registry.last()
  local state = {
    model = vim.tbl_contains(models, last.model) and last.model or models[1],
    effort = efforts and (vim.tbl_contains(efforts, last.effort) and last.effort or 'high') or nil,
  }

  local range = ctx.start_line == ctx.end_line and tostring(ctx.start_line)
    or (ctx.start_line .. '-' .. ctx.end_line)

  local function footer()
    local parts = {
      { ' ' .. backend.name .. ' ', 'SnacksFooterKey' },
      { ' model ', 'SnacksFooterDesc' },
      { ' ' .. state.model .. ' ', 'SnacksFooterKey' },
    }
    if state.effort then
      vim.list_extend(parts, { { ' effort ', 'SnacksFooterDesc' }, { ' ' .. state.effort .. ' ', 'SnacksFooterKey' } })
    end
    table.insert(parts, { '  <Tab> model', 'SnacksFooterDesc' })
    if efforts then
      table.insert(parts, { '  <S-Tab> effort', 'SnacksFooterDesc' })
    end
    table.insert(parts, { '  <C-s> launch  q cancel ', 'SnacksFooterDesc' })
    return parts
  end

  local win
  local function refresh_footer()
    if win and win:win_valid() then
      vim.api.nvim_win_set_config(win.win, { footer = footer(), footer_pos = 'center' })
    end
  end

  local function pick(kind, list)
    vim.ui.select(list, { prompt = kind }, function(choice)
      if choice then
        state[kind] = choice
        refresh_footer()
      end
      if win and win:win_valid() then
        win:focus()
      end
    end)
  end

  local function submit(self)
    local request = vim.trim(self:text())
    if request == '' then
      vim.notify('Prompt is empty', vim.log.levels.WARN, { title = 'Agents' })
      return
    end
    vim.cmd.stopinsert()
    self:close()
    registry.set_last({ model = state.model, effort = state.effort })
    on_submit({ model = state.model, effort = state.effort, request = request })
  end

  win = Snacks.win({
    position = 'float',
    width = 0.55,
    height = 0.3,
    border = 'rounded',
    enter = true,
    ft = 'markdown',
    title = (' Kick off agent · %s:%s '):format(ctx.file, range),
    title_pos = 'center',
    footer = footer(),
    footer_pos = 'center',
    bo = { buftype = 'nofile', bufhidden = 'wipe', swapfile = false },
    wo = { wrap = true, linebreak = true, spell = false, number = false, relativenumber = false },
    keys = {
      submit = { '<C-s>', submit, mode = { 'n', 'i' }, desc = 'launch' },
      submit_cr = { '<CR>', submit, mode = 'n', desc = 'launch' },
      cancel_esc = { '<Esc>', 'close', mode = 'n' },
      next_model = {
        '<Tab>',
        function()
          state.model = cycle(models, state.model, 1)
          refresh_footer()
        end,
        mode = { 'n', 'i' },
        desc = 'next model',
      },
      next_effort = {
        '<S-Tab>',
        function()
          if efforts then
            state.effort = cycle(efforts, state.effort, 1)
            refresh_footer()
          end
        end,
        mode = { 'n', 'i' },
        desc = 'next effort',
      },
      pick_model = { 'gm', function() pick('model', models) end, mode = 'n', desc = 'pick model' },
      pick_effort = {
        'ge',
        function()
          if efforts then
            pick('effort', efforts)
          end
        end,
        mode = 'n',
        desc = 'pick effort',
      },
    },
  })
  vim.cmd.startinsert()
  return win
end

return M
