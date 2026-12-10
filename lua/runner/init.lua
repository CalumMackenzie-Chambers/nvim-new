-- Project command runner.
--
-- Command sets come from <config>/runners/*.lua, <root>/.neovim/run.lua and the legacy
-- <root>/.neovim/run.json (see runner/sources.lua). A command is:
--   name         string (unique; used by :Run <name>)
--   desc         optional note shown after the name in the picker
--   cmd          string | string[] | fun(ctx): string|string[]
--                (a string is run through cmd.exe /c, or sh -c elsewhere)
--   cwd          directory to run in, relative to the root (default: root)
--   env          extra environment variables
--   errorformat  parse output into quickfix with this 'errorformat', or
--   compiler     ... with the one from this :compiler plugin
--   default      true to run with :Run default / <leader>rd
--   save         false to skip writing modified buffers first
-- ctx = { root = project root, file = current file ('' if none), cwd = run directory }
local M = {}

local sources = require('runner.sources')
local job = require('runner.job')
local quickfix = require('runner.quickfix')

M.efm = quickfix.efm
M.stop = job.stop
M.toggle_output = job.toggle

local is_win = vim.fn.has('win32') == 1
local last ---@type { cmd: table, ctx: table }?

--- Root of the current buffer's project (falls back to the cwd).
function M.root()
  local markers = { { '.git', '.neovim' } }
  local file = vim.bo.buftype == '' and vim.api.nvim_buf_get_name(0) or ''
  local root = (file ~= '' and vim.fs.root(file, markers)) or vim.fs.root(vim.fn.getcwd(), markers)
  return vim.fs.normalize(root or vim.fn.getcwd()), file
end

function M.commands(root)
  return (sources.commands(root or M.root()))
end

local function execute(cmd, ctx)
  if cmd.save ~= false then
    vim.cmd('silent! wall')
  end
  local argv = cmd.cmd
  if type(argv) == 'function' then
    local ok, res = pcall(argv, ctx)
    if not ok then
      return vim.notify(('runner: %s: %s'):format(cmd.name, res), vim.log.levels.ERROR)
    end
    argv = res
  end
  local display = type(argv) == 'table' and table.concat(argv, ' ') or argv
  local env = cmd.env
  if type(argv) == 'string' then
    if is_win then
      -- Hand the line to cmd.exe via an env var so libuv's argv quoting can't mangle it.
      -- cmd.exe won't expand %VARS% inside that value, so expand them here.
      argv = argv:gsub('%%([%w_]+)%%', function(var)
        return (env and env[var]) or vim.env[var]
      end)
      env = vim.tbl_extend('force', env or {}, { NVIM_RUN_CMD = argv })
      argv = { 'cmd.exe', '/d', '/c', '%NVIM_RUN_CMD%' }
    else
      argv = { 'sh', '-c', argv }
    end
  end
  local efm = cmd.errorformat or (cmd.compiler and quickfix.compiler_efm(cmd.compiler))

  last = { cmd = cmd, ctx = ctx }
  job.start({
    name = cmd.name,
    argv = argv,
    display = display,
    cwd = ctx.cwd,
    env = env,
    on_exit = function(code, lines, stopped)
      local summary = ('%s: %s in %.1fs'):format(cmd.name, stopped and 'stopped' or 'exit ' .. code, job.duration())
      local level = code == 0 and vim.log.levels.INFO or vim.log.levels.WARN
      if efm and not stopped then
        local count, errors = quickfix.set(lines, { efm = efm, cwd = ctx.cwd, title = cmd.name })
        if count > 0 then
          summary = ('%s, %d quickfix entries (%d errors)'):format(summary, count, errors)
          local win = vim.api.nvim_get_current_win()
          job.close() -- the quickfix list replaces the output split; <leader>ro brings it back
          quickfix.open()
          if vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_set_current_win(win)
          end
        else
          vim.cmd('cclose')
        end
      end
      vim.notify(summary, level)
    end,
  })
end

local function run_cmd(cmd, root, file)
  local cwd = cmd.cwd or '.'
  if vim.fn.isabsolutepath(cwd) == 0 then
    cwd = vim.fs.joinpath(root, cwd)
  end
  execute(cmd, { root = root, file = file, cwd = vim.fs.normalize(cwd) })
end

local function label(cmd)
  local desc = cmd.desc and ('  (%s)'):format(cmd.desc) or ''
  return ('%s%s%s  [%s]'):format(cmd.name, desc, cmd.default and ' (default)' or '', cmd.source_name)
end

--- Pick a command and run it.
function M.pick()
  local root, file = M.root()
  local cmds = M.commands(root)
  if #cmds == 0 then
    return vim.notify('runner: no commands for ' .. root .. ' (:RunEdit to add some)', vim.log.levels.WARN)
  end
  vim.ui.select(cmds, { prompt = 'Run', format_item = label }, function(cmd)
    if cmd then
      run_cmd(cmd, root, file)
    end
  end)
end

--- Run a command by name (case-insensitive); no name opens the picker.
function M.run(name)
  if not name or name == '' then
    return M.pick()
  end
  local root, file = M.root()
  for _, cmd in ipairs(M.commands(root)) do
    if cmd.name:lower() == name:lower() then
      return run_cmd(cmd, root, file)
    end
  end
  vim.notify('runner: no command named ' .. name, vim.log.levels.WARN)
end

function M.run_default()
  local root, file = M.root()
  for _, cmd in ipairs(M.commands(root)) do
    if cmd.default then
      return run_cmd(cmd, root, file)
    end
  end
  M.pick()
end

function M.rerun()
  if not last then
    return vim.notify('runner: nothing has run yet', vim.log.levels.WARN)
  end
  execute(last.cmd, last.ctx)
end

local TEMPLATE = {
  '-- Commands for this repository; see the runners/ folder in the nvim config.',
  "local efm = require('runner').efm",
  '',
  'return {',
  '  commands = {',
  "    { name = 'Build', cmd = { 'dotnet', 'build', '-nologo' }, errorformat = efm.msbuild, default = true },",
  '  },',
  '}',
}

--- Edit a runner file that applies here, or start a repo-local .neovim/run.lua.
function M.edit()
  local root = M.root()
  local _, srcs = sources.commands(root)
  local repo_lua = vim.fs.joinpath(root, '.neovim', 'run.lua')
  local paths, has_repo = {}, false
  for _, src in ipairs(srcs) do
    table.insert(paths, src.path)
    has_repo = has_repo or src.path == repo_lua
  end
  if not has_repo and not vim.uv.fs_stat(repo_lua) then
    table.insert(paths, repo_lua)
  end
  local function open(path)
    if not path then
      return
    end
    vim.cmd.edit(vim.fn.fnameescape(path))
    if not vim.uv.fs_stat(path) then
      vim.fn.mkdir(vim.fs.dirname(path), 'p')
      vim.api.nvim_buf_set_lines(0, 0, -1, false, TEMPLATE)
    end
  end
  if #paths == 1 then
    return open(paths[1])
  end
  vim.ui.select(paths, {
    prompt = 'Edit runner',
    format_item = function(p)
      return vim.fn.fnamemodify(p, ':~') .. (vim.uv.fs_stat(p) and '' or ' (new)')
    end,
  }, open)
end

local function complete(arglead, cmdline)
  local typed = cmdline:gsub('^%s*%S+%s*', ''):lower()
  local offset = #typed - #arglead -- completion only replaces the last word
  local out = {}
  for _, cmd in ipairs(M.commands()) do
    if vim.startswith(cmd.name:lower(), typed) then
      table.insert(out, cmd.name:sub(offset + 1))
    end
  end
  return out
end

function M.setup()
  local command = vim.api.nvim_create_user_command
  command('Run', function(o)
    M.run(o.args)
  end, { nargs = '?', complete = complete, desc = 'Run a project command' })
  command('RunLast', M.rerun, { desc = 'Rerun the last project command' })
  command('RunStop', M.stop, { desc = 'Stop the running project command' })
  command('RunOutput', M.toggle_output, { desc = 'Toggle the run output split' })
  command('RunEdit', M.edit, { desc = 'Edit the runner config for this project' })
end

return M
