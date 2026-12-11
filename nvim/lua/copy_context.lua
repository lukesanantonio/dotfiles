local M = {}

local function get_git_root()
  local file_dir = vim.fn.expand('%:p:h')
  if file_dir == '' then
    return nil
  end
  local result = vim.fn.systemlist('git -C ' .. vim.fn.shellescape(file_dir) .. ' rev-parse --show-toplevel 2>/dev/null')
  if vim.v.shell_error == 0 and #result > 0 then
    return result[1]
  end
  return nil
end

local function to_relative_path(filepath)
  if filepath == '' then
    return '[scratch]'
  end
  local git_root = get_git_root()
  if git_root and filepath:sub(1, #git_root) == git_root then
    return filepath:sub(#git_root + 2)
  end
  local cwd = vim.fn.getcwd()
  if filepath:sub(1, #cwd) == cwd then
    return filepath:sub(#cwd + 2)
  end
  return filepath
end

-- Captures a line range of the current buffer as a context table
function M.capture(start_line, end_line)
  local bufnr = vim.api.nvim_get_current_buf()
  local filepath = vim.api.nvim_buf_get_name(bufnr)
  local filetype = vim.bo[bufnr].filetype
  local lines = vim.api.nvim_buf_get_lines(bufnr, start_line - 1, end_line, false)

  return {
    file = to_relative_path(filepath),
    abs_path = filepath,
    root = get_git_root() or vim.fn.getcwd(),
    language = filetype ~= '' and filetype or 'plaintext',
    start_line = start_line,
    end_line = end_line,
    text = table.concat(lines, '\n'),
  }
end

-- Copies the context JSON to the clipboard and returns the captured context
function M.copy(start_line, end_line)
  local ctx = M.capture(start_line, end_line)

  local payload = vim.fn.json_encode({
    file = ctx.file,
    language = ctx.language,
    lines = { ['end'] = end_line, start = start_line },
    text = ctx.text,
  })

  vim.fn.setreg('+', payload)
  vim.fn.setreg('*', payload)

  local range_label = start_line == end_line
    and ('line ' .. start_line)
    or ('lines ' .. start_line .. '–' .. end_line)

  vim.notify(
    ('Copied %s (%s)'):format(ctx.file, range_label),
    vim.log.levels.INFO,
    { title = 'Copy Context' }
  )
  return ctx
end

-- Called by g@ after a motion completes; delegates to the command so there is one entry point
function M.operator_func(_motion_type)
  vim.cmd(vim.fn.line("'[") .. ',' .. vim.fn.line("']") .. 'CopyContext')
end

-- Normal-mode entry point: sets operatorfunc then returns g@ to accept a motion
function M.start_operator()
  vim.o.operatorfunc = "v:lua.require'copy_context'.operator_func"
  return 'g@'
end

-- Copies just the relative file path to the clipboard
function M.copy_filepath()
  local bufnr = vim.api.nvim_get_current_buf()
  local filepath = vim.api.nvim_buf_get_name(bufnr)
  local rel_path = to_relative_path(filepath)
  vim.fn.setreg('+', rel_path)
  vim.fn.setreg('*', rel_path)
  vim.notify(('Copied %s'):format(rel_path), vim.log.levels.INFO, { title = 'Copy Context' })
end

-- Register the :CopyContext command (range defaults to current line)
vim.api.nvim_create_user_command('CopyContext', function(opts)
  M.copy(opts.line1, opts.line2)
end, { range = true, desc = 'Copy context as JSON to clipboard' })

return M
