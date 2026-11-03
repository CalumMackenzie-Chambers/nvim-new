-- Make externally installed tools visible to Neovim (replaces Mason).
-- Neovim runs language servers / formatters by executable name, so all that
-- matters is PATH. See scripts/install-tools.ps1 for what gets installed where.
local sep = vim.fn.has('win32') == 1 and ';' or ':'

local function prepend(dir)
  if dir and vim.uv.fs_stat(dir) then
    vim.env.PATH = dir .. sep .. vim.env.PATH
    return true
  end
end

-- Node-based servers + prettier live in a fixed prefix, not `npm -g`, so they
-- don't disappear when fnm switches Node version per project.
prepend(vim.fs.joinpath(vim.fn.stdpath('data'), 'tools', 'node_modules', '.bin'))

-- winget's LuaLS package registers its root folder on PATH instead of bin/.
if vim.env.LOCALAPPDATA then
  local pattern = vim.fs.joinpath(vim.env.LOCALAPPDATA,
    'Microsoft/WinGet/Packages/LuaLS.lua-language-server_*/bin')
  for _, dir in ipairs(vim.fn.glob(pattern, false, true)) do
    prepend(dir)
  end
end

-- dotnet tools (roslyn-language-server, vb-ls, csharpier) and cargo/rustup.
local home = vim.uv.os_homedir()
prepend(vim.fs.joinpath(home, '.dotnet', 'tools'))
prepend(vim.fs.joinpath(home, '.cargo', 'bin'))

-- Run language servers with fnm's *default* Node regardless of the project's
-- .nvmrc (the tools above need Node >= 22). :terminal and the project runner
-- still see the project's Node, because this only applies to LSP processes.
if vim.env.APPDATA then
  local fnm_default = vim.fs.joinpath(vim.env.APPDATA, 'fnm', 'aliases', 'default')
  if vim.uv.fs_stat(fnm_default) then
    vim.lsp.config('*', { cmd_env = { PATH = fnm_default .. sep .. vim.env.PATH } })
  end
end
