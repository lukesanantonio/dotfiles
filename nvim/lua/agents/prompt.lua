-- Builds the system prompt, user prompt, and display name for a kicked-off task
local M = {}

local function range_label(ctx)
  if ctx.start_line == ctx.end_line then
    return ('line %d'):format(ctx.start_line)
  end
  return ('lines %d-%d'):format(ctx.start_line, ctx.end_line)
end

M.system_template = [[
You were launched in the background from the user's editor to make one focused change.
The user is not watching and cannot answer questions, so work autonomously.

Scope:
- The target is %s (%s). Change only that code and whatever the request strictly requires.
- Beyond what was asked, do not refactor, reformat, rename, add features, add comments, or "improve" code.
- Do not touch other files unless the request cannot be completed without it.
- Do not run broad formatters, codegen, dependency installs, or git commands that change history or the index.

Concurrency:
- Work directly in the current checkout so the user sees your edits in their editor. Do not create or switch to a git worktree or branch.
- Other agents and the user may be editing this repository at the same time.
- If an edit fails because the file changed, re-read the file and redo your change against its current content.
- Never revert or overwrite changes you did not make.

Completion:
- See the change through to completion. If the code has an obvious fast check (type check or a single test for this file), run it.
- When done, reply with a short summary of what you changed. Do not do anything more than asked.]]

function M.system_prompt(ctx)
  return M.system_template:format(ctx.file, range_label(ctx))
end

function M.user_prompt(ctx, request)
  return table.concat({
    request,
    '',
    ('Selected in the editor: %s (%s)'):format(ctx.file, range_label(ctx)),
    '```' .. ctx.language,
    ctx.text,
    '```',
  }, '\n')
end

function M.name(ctx, request)
  local summary = vim.trim(request:gsub('%s+', ' '))
  if vim.fn.strchars(summary) > 40 then
    summary = vim.fn.strcharpart(summary, 0, 40) .. '…'
  end
  local where = vim.fn.fnamemodify(ctx.file, ':t') .. ':' .. ctx.start_line
  return where .. ' · ' .. summary
end

return M
