-- Persists sessions launched from nvim (plus last-used launcher choices)
local M = {}

local path = vim.fn.stdpath('state') .. '/agents/sessions.json'
local MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000

---@class AgentRecord
---@field id string
---@field backend string
---@field name string
---@field file string
---@field start_line integer
---@field end_line integer
---@field abs_path string
---@field cwd string
---@field request string
---@field model string
---@field effort? string
---@field started integer   epoch ms
---@field finished? boolean set once we have notified completion

local data -- { sessions = table<string, AgentRecord>, last = { model?, effort? } }

local function load()
  if data then
    return data
  end
  data = { sessions = {}, last = {} }
  local f = io.open(path, 'r')
  if f then
    local ok, decoded = pcall(vim.json.decode, f:read('*a'))
    f:close()
    if ok and type(decoded) == 'table' then
      data.sessions = decoded.sessions or {}
      data.last = decoded.last or {}
    end
  end
  local now = os.time() * 1000
  for id, rec in pairs(data.sessions) do
    if now - (rec.started or 0) > MAX_AGE_MS then
      data.sessions[id] = nil
    end
  end
  return data
end

local function save()
  vim.fn.mkdir(vim.fn.fnamemodify(path, ':h'), 'p')
  local f = io.open(path, 'w')
  if f then
    -- empty tables would encode as [] and break `pairs` on reload of `sessions`
    f:write(vim.json.encode({
      sessions = next(data.sessions) and data.sessions or vim.empty_dict(),
      last = next(data.last) and data.last or vim.empty_dict(),
    }))
    f:close()
  end
end

---@param rec AgentRecord
function M.add(rec)
  load().sessions[rec.id] = rec
  save()
end

---@return AgentRecord?
function M.get(id)
  return load().sessions[id]
end

function M.update(id, fields)
  local rec = load().sessions[id]
  if rec then
    load().sessions[id] = vim.tbl_extend('force', rec, fields)
    save()
  end
end

function M.remove(id)
  load().sessions[id] = nil
  save()
end

---@return table<string, AgentRecord>
function M.all()
  return load().sessions
end

function M.last()
  return load().last
end

function M.set_last(fields)
  load().last = vim.tbl_extend('force', load().last, fields)
  save()
end

return M
