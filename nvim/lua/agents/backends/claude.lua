-- Claude Code backend: wraps `claude --bg` and `claude agents`.
-- Every backend implements the same interface; see agents/init.lua.
local M = {}

M.name = 'claude'

-- Env vars claudecode.nvim uses to attach a session to nvim's IDE websocket.
-- Stripped on spawn so background sessions never route edits through nvim diffs.
local IDE_ENV = { 'CLAUDE_CODE_SSE_PORT', 'ENABLE_IDE_INTEGRATION', 'FORCE_CODE_TERMINAL' }

M.opts = {
  models = { 'opus', 'fable', 'sonnet', 'haiku' },
  efforts = { 'low', 'medium', 'high', 'xhigh', 'max' },
  permission_mode = 'auto',
  -- Edits must land in the checkout the user has open, so no worktree hopping
  disallowed_tools = { 'EnterWorktree' },
}

function M.models()
  return M.opts.models
end

function M.efforts()
  return M.opts.efforts
end

local function strip_ansi(s)
  return (s:gsub('\27%[[%d;?]*%a', ''))
end

---@param task AgentTask
---@param cb fun(err?: string, id?: string)
function M.spawn(task, cb)
  local cmd = { 'env' }
  for _, var in ipairs(IDE_ENV) do
    vim.list_extend(cmd, { '-u', var })
  end
  vim.list_extend(cmd, {
    'claude', '--bg',
    '--name', task.name,
    '--model', task.model,
    '--permission-mode', M.opts.permission_mode,
    '--append-system-prompt', task.system_prompt,
  })
  if #M.opts.disallowed_tools > 0 then
    -- `=` form so the variadic flag can't swallow the arguments after it
    table.insert(cmd, '--disallowed-tools=' .. table.concat(M.opts.disallowed_tools, ','))
  end
  if task.effort then
    vim.list_extend(cmd, { '--effort', task.effort })
  end
  -- `--` so a prompt starting with "-" is never parsed as a flag
  vim.list_extend(cmd, { '--', task.prompt })

  vim.system(cmd, { cwd = task.cwd, text = true }, function(res)
    local out = strip_ansi((res.stdout or '') .. (res.stderr or ''))
    local id = out:match('backgrounded%s*·%s*(%x+)')
    vim.schedule(function()
      if res.code ~= 0 or not id then
        cb(vim.trim(out) ~= '' and vim.trim(out) or ('claude exited with code ' .. res.code))
      else
        cb(nil, id)
      end
    end)
  end)
end

---@class AgentSession
---@field id string         short id used by attach/stop/rm
---@field session_id string full uuid (transcript file name)
---@field name string
---@field cwd string
---@field kind string       "interactive" | "background"
---@field status string     "busy" | "idle" | "done" | "stopped" | ...
---@field started integer   epoch ms
---@field live boolean      process still running

local function normalize(s)
  -- `status` (busy/idle) is live activity; `state` (done/stopped/...) is lifecycle
  local status = s.status == 'busy' and 'busy' or s.state or s.status or '?'
  return {
    id = s.id or (s.sessionId or ''):sub(1, 8),
    session_id = s.sessionId,
    name = s.name or '',
    cwd = s.cwd or '',
    kind = s.kind or '?',
    status = status,
    started = s.startedAt or 0,
    live = s.pid ~= nil,
  }
end

---@param cb fun(err?: string, sessions?: AgentSession[])
function M.list(cb)
  vim.system({ 'claude', 'agents', '--json', '--all' }, { text = true }, function(res)
    local ok, decoded = pcall(vim.json.decode, res.stdout or '')
    vim.schedule(function()
      if res.code ~= 0 or not ok or type(decoded) ~= 'table' then
        return cb('claude agents failed: ' .. vim.trim(res.stderr or ''))
      end
      cb(nil, vim.tbl_map(normalize, decoded))
    end)
  end)
end

-- True once the session finished its turn (or was stopped)
function M.is_finished(session)
  return session.status ~= 'busy'
end

function M.attach_cmd(id)
  return { 'claude', 'attach', id }
end

local function run(args, cb)
  vim.system(args, { text = true }, function(res)
    vim.schedule(function()
      if cb then
        cb(res.code ~= 0 and vim.trim((res.stderr or '') .. (res.stdout or '')) or nil)
      end
    end)
  end)
end

function M.stop(id, cb)
  run({ 'claude', 'stop', id }, cb)
end

function M.remove(id, cb)
  run({ 'claude', 'rm', id }, cb)
end

-- Transcript lives at ~/.claude/projects/<cwd with non-alnum as "-">/<uuid>.jsonl
local function transcript_path(session)
  if not session.session_id then
    return nil
  end
  local base = vim.fn.expand('~/.claude/projects/')
  local guess = base .. session.cwd:gsub('[^%w]', '-') .. '/' .. session.session_id .. '.jsonl'
  if vim.uv.fs_stat(guess) then
    return guess
  end
  local found = vim.fn.glob(base .. '*/' .. session.session_id .. '.jsonl', false, true)
  return found[1]
end

local function summarize_tool(block)
  local input = block.input or {}
  local arg = input.file_path or input.path or input.command or input.pattern or input.description or ''
  arg = tostring(arg):gsub('\n.*', '')
  if #arg > 100 then
    arg = arg:sub(1, 100) .. '…'
  end
  return ('- `%s` %s'):format(block.name or 'tool', arg)
end

-- Markdown rendering of the conversation, newest last
---@return string[]
function M.transcript(session, max_lines)
  local path = transcript_path(session)
  if not path then
    return { '_No transcript found._' }
  end
  local out = {}
  for line in io.lines(path) do
    local ok, entry = pcall(vim.json.decode, line)
    if ok and type(entry) == 'table' and not entry.isSidechain and type(entry.message) == 'table' then
      local content = entry.message.content
      if entry.type == 'user' and type(content) == 'string' then
        vim.list_extend(out, { '', '## ❯ You', '' })
        vim.list_extend(out, vim.split(content, '\n'))
      elseif entry.type == 'assistant' and type(content) == 'table' then
        for _, block in ipairs(content) do
          if block.type == 'text' and block.text ~= '' then
            vim.list_extend(out, { '' })
            vim.list_extend(out, vim.split(block.text, '\n'))
          elseif block.type == 'tool_use' then
            table.insert(out, summarize_tool(block))
          end
        end
      end
    end
  end
  max_lines = max_lines or 400
  if #out > max_lines then
    out = vim.list_slice(out, #out - max_lines + 1, #out)
    table.insert(out, 1, '_…earlier output trimmed…_')
  end
  return out
end

return M
