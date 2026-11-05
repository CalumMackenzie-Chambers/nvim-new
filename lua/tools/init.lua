-- Registry of the external tools this config expects (no Mason: everything
-- is installed by scripts/install-tools.ps1 and found on PATH).
--
-- Used by:
--   :checkhealth tools   full report, errors for what the current project needs
--   M.setup()            one-off hint when you open a file whose tool is missing
local M = {}

local SCRIPT = 'pwsh -File ~/.config/nvim/scripts/install-tools.ps1'
M.script = SCRIPT

local function exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

local function glob(root, pattern)
  return #vim.fn.glob(vim.fs.joinpath(root, pattern), false, true) > 0
end

function M.node()
  local dir = vim.env.APPDATA and vim.fs.joinpath(vim.env.APPDATA, 'fnm', 'aliases', 'default') or nil
  local exe = dir and vim.fs.joinpath(dir, 'node.exe')
  if exe and exists(exe) then
    return exe
  end
  local path = vim.fn.exepath('node')
  return path ~= '' and path or nil
end

-- Rustup puts proxies for every component in ~/.cargo/bin, so the exe being
-- on PATH proves nothing: ask rustup what is really installed (health only).
local function rust_component(name)
  return function()
    local ok, res = pcall(function()
      return vim.system({ 'rustup', 'component', 'list', '--installed' }, { text = true }):wait(5000)
    end)
    if ok and res.code == 0 and res.stdout:find(name .. '-', 1, true) then
      return vim.fn.exepath(name == 'clippy' and 'cargo-clippy' or name)
    end
  end
end

local VSWHERE = [[C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe]]
local function msbuild()
  if not exists(VSWHERE) then
    return nil
  end
  local res = vim
    .system(
      { VSWHERE, '-latest', '-requires', 'Microsoft.Component.MSBuild', '-find', [[MSBuild\**\Bin\MSBuild.exe]] },
      { text = true }
    )
    :wait(10000)
  return vim.split(res.stdout or '', '\n', { trimempty = true })[1]
end

local NETFX = [[C:\Program Files (x86)\Reference Assemblies\Microsoft\Framework\.NETFramework\v4.8]]

local npm = 'install-tools.ps1 (npm step: installs into nvim-data/tools, not npm -g)'

-- Each tool:
--   exe        executable name (what `found` checks by default)
--   why        what breaks without it
--   install    command(s) / advice
--   found      optional function -> path|nil (replaces the PATH lookup)
--   fts        filetypes that want it (default: the group's); hint on open
--   when(buf)  optional extra condition for the hint
--   optional   only a warning in :checkhealth
--   hint=false never show the on-open hint (slow `found`)
M.groups = {
  {
    name = 'Core',
    always = true,
    tools = {
      { exe = 'git', why = 'statusline branch, git pickers', install = 'winget install Git.Git' },
      { exe = 'rg', why = 'fzf-lua live grep', install = 'winget install BurntSushi.ripgrep.MSVC' },
      { exe = 'fd', why = 'fzf-lua file picker', install = 'winget install sharkdp.fd' },
      { exe = 'fzf', why = 'fzf-lua', install = 'winget install junegunn.fzf' },
      {
        exe = 'tree-sitter',
        why = 'builds treesitter parsers (:TSUpdate)',
        install = 'winget install tree-sitter.tree-sitter-cli',
      },
      { exe = 'zig', why = 'C compiler for treesitter parsers', install = 'winget install zig.zig' },
    },
  },
  {
    name = 'Lua (this config)',
    fts = { 'lua' },
    project = function(root)
      return exists(vim.fs.joinpath(root, 'stylua.toml')) or exists(vim.fs.joinpath(root, '.luarc.json'))
    end,
    tools = {
      { exe = 'lua-language-server', why = 'Lua LSP', install = 'winget install LuaLS.lua-language-server' },
      { exe = 'stylua', why = 'Lua format on save', install = 'winget install JohnnyMorganz.StyLua' },
    },
  },
  {
    name = 'Web (TypeScript, Astro, Solid, Tailwind)',
    fts = { 'javascript', 'typescript', 'javascriptreact', 'typescriptreact', 'astro', 'html', 'css', 'json' },
    project = function(root)
      return exists(vim.fs.joinpath(root, 'package.json'))
    end,
    tools = {
      {
        exe = 'node',
        why = 'runs every web language server (needs >= 22)',
        found = M.node,
        install = 'fnm install --lts && fnm default lts-latest',
      },
      {
        exe = 'typescript-language-server',
        why = 'TypeScript/JavaScript LSP',
        install = npm,
        fts = { 'javascript', 'typescript', 'javascriptreact', 'typescriptreact' },
      },
      { exe = 'astro-ls', why = 'Astro LSP', install = npm, fts = { 'astro' } },
      {
        exe = 'tailwindcss-language-server',
        why = 'Tailwind class completion',
        install = npm,
        fts = { 'html', 'css', 'astro', 'typescriptreact', 'javascriptreact', 'aspx', 'razor' },
      },
      {
        exe = 'vscode-eslint-language-server',
        why = 'ESLint diagnostics',
        install = npm,
        fts = { 'javascript', 'typescript', 'javascriptreact', 'typescriptreact' },
      },
      { exe = 'vscode-html-language-server', why = 'HTML LSP', install = npm, fts = { 'html', 'aspx' } },
      { exe = 'vscode-css-language-server', why = 'CSS LSP', install = npm, fts = { 'css', 'scss', 'less' } },
      { exe = 'vscode-json-language-server', why = 'JSON LSP', install = npm, fts = { 'json', 'jsonc' } },
      {
        exe = 'prettier',
        why = 'format on save (projects with a prettier config)',
        install = npm,
        when = function(buf)
          return require('util.format').opted_in(buf, 'prettier')
        end,
      },
    },
  },
  {
    name = '.NET (C#, Razor/Blazor, Avalonia)',
    fts = { 'cs', 'razor' },
    project = function(root)
      return glob(root, '*.sln') or glob(root, '*.slnx') or glob(root, '*.csproj')
    end,
    tools = {
      { exe = 'dotnet', why = '.NET SDK (LSPs, builds)', install = 'winget install Microsoft.DotNet.SDK.10' },
      {
        exe = 'roslyn-language-server',
        why = 'C# + Razor LSP',
        install = 'dotnet tool install -g roslyn-language-server --prerelease',
      },
      {
        exe = 'csharpier',
        why = 'C# format on save (projects with csharpier configured)',
        install = 'dotnet tool install -g csharpier',
        fts = { 'cs' },
        when = function(buf)
          return require('util.format').opted_in(buf, 'csharpier')
        end,
      },
    },
  },
  {
    name = 'VB.NET WebForms (eComV4)',
    fts = { 'vb', 'aspx' },
    project = function(root)
      return glob(root, '*.vbproj') or glob(root, '*/*.vbproj')
    end,
    tools = {
      {
        exe = 'vb-ls',
        why = 'VB.NET LSP (see also :checkhealth vb_ls)',
        install = 'dotnet tool install -g vb-ls',
        fts = { 'vb' },
      },
      {
        exe = 'webforms',
        why = 'webforms-tools: regenerates .designer.vb on save',
        fts = { 'aspx' },
        install = {
          'git clone https://github.com/PharmicaUK/webforms-tools ~/projects/webforms-tools',
          'then: ' .. SCRIPT .. ' (packs and installs it)',
        },
      },
      {
        exe = 'MSBuild',
        why = 'project runner builds (<leader><leader>)',
        found = msbuild,
        hint = false,
        install = 'Visual Studio or VS Build Tools with the MSBuild component (Visual Studio Installer)',
      },
      {
        exe = '.NET Framework 4.8 reference assemblies',
        why = 'webforms-tools resolves asp: control types from them',
        found = function()
          return exists(NETFX) and NETFX or nil
        end,
        hint = false,
        install = '.NET Framework 4.8 Developer Pack (Visual Studio Installer: ".NET Framework 4.8 targeting pack")',
      },
    },
  },
  {
    name = 'Rust / Bevy',
    fts = { 'rust' },
    project = function(root)
      return exists(vim.fs.joinpath(root, 'Cargo.toml'))
    end,
    tools = {
      {
        exe = 'cargo',
        why = 'Rust toolchain',
        install = 'winget install Rustlang.Rustup, then: rustup default stable',
      },
      {
        exe = 'rust-analyzer',
        why = 'Rust LSP',
        found = rust_component('rust-analyzer'),
        hint = false,
        install = 'rustup component add rust-analyzer',
      },
      {
        exe = 'rustfmt',
        why = 'Rust format on save',
        found = rust_component('rustfmt'),
        hint = false,
        install = 'rustup component add rustfmt',
      },
      {
        exe = 'clippy',
        why = 'rust-analyzer check command',
        found = rust_component('clippy'),
        hint = false,
        install = 'rustup component add clippy',
      },
      { exe = 'taplo', why = 'Cargo.toml / TOML LSP', install = 'winget install tamasfe.taplo', fts = { 'toml' } },
      {
        exe = 'wgsl-analyzer',
        why = 'Bevy shader (.wgsl) LSP',
        fts = { 'wgsl' },
        optional = true,
        install = 'cargo install --locked --git https://github.com/wgsl-analyzer/wgsl-analyzer wgsl-analyzer',
      },
    },
  },
}

-- Path of the tool, or nil.
function M.find(tool)
  if tool.found then
    return tool.found()
  end
  local path = vim.fn.exepath(tool.exe)
  return path ~= '' and path or nil
end

function M.install_lines(tool)
  return type(tool.install) == 'table' and tool.install or { tool.install }
end

-- One notification per missing tool per session, when a file wants it.
local hinted = {}

local function check_buf(buf)
  local ft = vim.bo[buf].filetype
  if ft == '' or vim.bo[buf].buftype ~= '' then
    return
  end
  local missing = {}
  for _, group in ipairs(M.groups) do
    for _, tool in ipairs(group.tools) do
      local fts = tool.fts or group.fts or {}
      if
        tool.hint ~= false
        and not hinted[tool.exe]
        and vim.tbl_contains(fts, ft)
        and (not tool.when or tool.when(buf))
        and not M.find(tool)
      then
        hinted[tool.exe] = true
        table.insert(
          missing,
          ('%s (%s)\n  install: %s'):format(tool.exe, tool.why, table.concat(M.install_lines(tool), '\n  '))
        )
      end
    end
  end
  if #missing > 0 then
    vim.notify(
      'Missing tools for ' .. ft .. ':\n' .. table.concat(missing, '\n') .. '\n:checkhealth tools for the full report',
      vim.log.levels.WARN
    )
  end
end

function M.setup()
  vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('tools_hint', { clear = true }),
    callback = function(args)
      -- After the file has loaded/rendered, so startup is never slowed.
      vim.defer_fn(function()
        if vim.api.nvim_buf_is_valid(args.buf) then
          check_buf(args.buf)
        end
      end, 200)
    end,
  })
end

return M
