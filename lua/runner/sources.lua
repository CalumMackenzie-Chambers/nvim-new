-- Finds the command sets that apply to a project root and merges them.
--
-- Precedence (first wins when two commands share a name):
--   1. <root>/.neovim/run.lua   (per repo, gated by vim.secure trust prompt)
--   2. <config>/runners/*.lua   (global, alphabetical; applied when match/markers say so)
--   3. <root>/.neovim/run.json  (legacy format)
-- A spec's `commands` may be a list or a function(root) returning one.
local M = {}

M.dir = vim.fs.joinpath(vim.fn.stdpath('config'), 'runners')

local cache = {} ---@type table<string, { mtime: integer, value: any }>

-- Load a file once and reuse the result until its mtime changes, so runner files
-- can keep state (e.g. a resolved tool path) in module-level locals.
local function load_cached(path, loader)
  local stat = vim.uv.fs_stat(path)
  if not stat then
    return nil
  end
  local mtime = stat.mtime.sec * 1e9 + stat.mtime.nsec
  local hit = cache[path]
  if hit and hit.mtime == mtime then
    return hit.value
  end
  local ok, value = pcall(loader, path)
  if not ok then
    vim.notify(('runner: failed to load %s\n%s'):format(path, value), vim.log.levels.ERROR)
    value = nil
  end
  cache[path] = { mtime = mtime, value = value }
  return value
end

local function load_json(path)
  local f = assert(io.open(path, 'r'))
  local data = vim.json.decode(f:read('*a'))
  f:close()
  local commands = {}
  for _, c in ipairs(data.commands or {}) do
    table.insert(commands, {
      name = c.name or c.key,
      cmd = c.command,
      cwd = c.cwd,
      errorformat = c.error_format,
      default = data.default ~= nil and c.key == data.default,
    })
  end
  return { commands = commands }
end

local function load_repo_lua(path)
  if not vim.uv.fs_stat(path) then
    return nil
  end
  local src = vim.secure.read(path) -- prompts once per file version; nil if not trusted
  if not src then
    return nil
  end
  local chunk, err = load(src, '@' .. path)
  if not chunk then
    vim.notify('runner: ' .. err, vim.log.levels.ERROR)
    return nil
  end
  local ok, value = pcall(chunk)
  if not ok then
    vim.notify('runner: ' .. value, vim.log.levels.ERROR)
    return nil
  end
  return value
end

local function matches(spec, root)
  if spec.match then
    local ok, res = pcall(spec.match, root)
    return ok and res
  end
  for _, marker in ipairs(spec.markers or {}) do
    if vim.uv.fs_stat(vim.fs.joinpath(root, marker)) then
      return true
    end
  end
  return spec.markers == nil
end

--- Sources (files) that apply to root, in precedence order.
---@param root string
---@return { path: string, spec: table }[]
function M.sources(root)
  local out = {}
  local function add(path, spec)
    if type(spec) == 'table' then
      if spec.commands == nil and vim.islist(spec) then
        spec = { commands = spec }
      end
      table.insert(out, { path = path, spec = spec })
    end
  end

  local repo_lua = vim.fs.joinpath(root, '.neovim', 'run.lua')
  add(repo_lua, load_repo_lua(repo_lua))

  local files = {}
  for name, type in vim.fs.dir(M.dir) do
    if type == 'file' and name:match('%.lua$') then
      table.insert(files, name)
    end
  end
  table.sort(files)
  for _, name in ipairs(files) do
    local path = vim.fs.joinpath(M.dir, name)
    local spec = load_cached(path, dofile)
    if type(spec) == 'table' and matches(spec, root) then
      add(path, spec)
    end
  end

  local json = vim.fs.joinpath(root, '.neovim', 'run.json')
  add(json, load_cached(json, load_json))
  return out
end

--- All commands for root, de-duplicated by name. Each is a shallow copy with `source` set.
---@param root string
---@return table[] commands, { path: string, spec: table }[] sources
function M.commands(root)
  local srcs = M.sources(root)
  local out, seen = {}, {}
  for _, src in ipairs(srcs) do
    local list = src.spec.commands
    if type(list) == 'function' then
      local ok, res = pcall(list, root)
      if not ok then
        vim.notify(('runner: %s commands failed\n%s'):format(src.path, res), vim.log.levels.ERROR)
      end
      list = ok and res or nil
    end
    for _, cmd in ipairs(list or {}) do
      if cmd.name and not seen[cmd.name] then
        seen[cmd.name] = true
        local copy = vim.tbl_extend('force', {}, cmd)
        copy.source = src.path
        copy.source_name = src.spec.name or vim.fn.fnamemodify(src.path, ':t:r')
        table.insert(out, copy)
      end
    end
  end
  return out, srcs
end

return M
