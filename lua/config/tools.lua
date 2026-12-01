-- Make externally installed tools visible to Neovim (replaces Mason).
-- Neovim runs language servers / formatters by executable name, so all that
-- matters is PATH. See scripts/install-tools.ps1 (Windows) and
-- scripts/install-tools.sh (Linux) for what gets installed where.
local M = {}

local is_win = vim.fn.has('win32') == 1
local sep = is_win and ';' or ':'
local home = vim.uv.os_homedir()

local function prepend(dir)
  if dir and vim.uv.fs_stat(dir) then
    vim.env.PATH = dir .. sep .. vim.env.PATH
    return true
  end
end

-- Directory holding fnm's *default* Node (node.exe on Windows, bin/node on
-- Linux), or nil when fnm isn't set up.
function M.node_dir()
  local fnm
  if vim.env.FNM_DIR then
    fnm = vim.env.FNM_DIR
  elseif is_win then
    fnm = vim.env.APPDATA and vim.fs.joinpath(vim.env.APPDATA, 'fnm')
  else
    local xdg = vim.env.XDG_DATA_HOME or vim.fs.joinpath(home, '.local', 'share')
    fnm = vim.fs.joinpath(xdg, 'fnm')
    if not vim.uv.fs_stat(fnm) then
      fnm = vim.fs.joinpath(home, '.fnm') -- older fnm default
    end
  end
  if not fnm then
    return nil
  end
  local dir = vim.fs.joinpath(fnm, 'aliases', 'default')
  if not is_win then
    dir = vim.fs.joinpath(dir, 'bin')
  end
  return vim.uv.fs_stat(dir) and dir or nil
end

-- Node-based servers + prettier + tree-sitter CLI live in a fixed prefix,
-- not `npm -g`, so they don't disappear when fnm switches Node version.
local tools = vim.fs.joinpath(vim.fn.stdpath('data'), 'tools')
prepend(vim.fs.joinpath(tools, 'node_modules', '.bin'))

if is_win and vim.env.LOCALAPPDATA then
  -- winget's LuaLS package registers its root folder on PATH instead of bin/.
  local pattern = vim.fs.joinpath(vim.env.LOCALAPPDATA, 'Microsoft/WinGet/Packages/LuaLS.lua-language-server_*/bin')
  for _, dir in ipairs(vim.fn.glob(pattern, false, true)) do
    prepend(dir)
  end
else
  -- install-tools.sh unpacks the LuaLS release here when no package exists.
  prepend(vim.fs.joinpath(tools, 'lua-language-server', 'bin'))
  prepend(vim.fs.joinpath(home, '.local', 'bin'))
end

-- Elixir + Erlang (their Windows installers don't always add themselves to PATH)
-- and ~/.local/bin (expert, the Elixir LSP).
if is_win then
  prepend([[C:\Program Files\Erlang OTP\bin]])
  prepend([[C:\Program Files\Elixir\bin]])
  prepend(vim.fs.joinpath(home, '.local', 'bin'))
end

-- dotnet tools (roslyn-language-server, vb-ls, csharpier) and cargo/rustup.
prepend(vim.fs.joinpath(home, '.dotnet', 'tools'))
prepend(vim.fs.joinpath(home, '.cargo', 'bin'))

-- Run language servers with fnm's *default* Node regardless of the project's
-- .nvmrc (the tools above need Node >= 22). :terminal and the project runner
-- still see the project's Node, because this only applies to LSP processes.
local node_dir = M.node_dir()
if node_dir then
  vim.lsp.config('*', { cmd_env = { PATH = node_dir .. sep .. vim.env.PATH } })
end

return M
