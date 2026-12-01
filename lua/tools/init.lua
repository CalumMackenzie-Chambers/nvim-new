-- Registry of the external tools this config expects (no Mason: everything
-- is installed by scripts/install-tools.ps1 and found on PATH).
--
-- Used by:
--   :checkhealth tools   full report, errors for what the current project needs
--   M.setup()            one-off hint when you open a file whose tool is missing
local M = {}

local is_win = vim.fn.has('win32') == 1

local SCRIPT = is_win and 'pwsh -File ~/.config/nvim/scripts/install-tools.ps1'
  or '~/.config/nvim/scripts/install-tools.sh'
M.script = SCRIPT

-- Install advice per OS: a winget id on Windows, free text on Linux.
local function pkg(winget, linux)
  return is_win and ('winget install ' .. winget) or linux
end
-- Linux: a distro package that install-tools.sh also installs.
local function distro(name)
  return pkg(name[1], ('%s (package manager), or %s'):format(name[2], SCRIPT))
end

local function exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

local function glob(root, pattern)
  return #vim.fn.glob(vim.fs.joinpath(root, pattern), false, true) > 0
end

function M.node()
  local dir = require('config.tools').node_dir()
  local exe = dir and vim.fs.joinpath(dir, is_win and 'node.exe' or 'node')
  if exe and exists(exe) then
    return exe
  end
  local path = vim.fn.exepath('node')
  return path ~= '' and path or nil
end

local function first_exe(names)
  return function()
    for _, n in ipairs(names) do
      local p = vim.fn.exepath(n)
      if p ~= '' then
        return p
      end
    end
  end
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

local npm = SCRIPT .. ' (npm step: installs into stdpath("data")/tools, not npm -g)'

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
      { exe = 'git', why = 'statusline branch, git pickers', install = distro({ 'Git.Git', 'git' }) },
      { exe = 'rg', why = 'fzf-lua live grep', install = distro({ 'BurntSushi.ripgrep.MSVC', 'ripgrep' }) },
      {
        exe = 'fd',
        why = 'fzf-lua file picker',
        found = first_exe({ 'fd', 'fdfind' }), -- Debian/Ubuntu call it fdfind
        install = distro({ 'sharkdp.fd', 'fd / fd-find' }),
      },
      { exe = 'fzf', why = 'fzf-lua', install = distro({ 'junegunn.fzf', 'fzf' }) },
      {
        exe = 'tree-sitter',
        why = 'builds treesitter parsers (:TSUpdate)',
        install = pkg('tree-sitter.tree-sitter-cli', npm),
      },
      is_win and { exe = 'zig', why = 'C compiler for treesitter parsers', install = 'winget install zig.zig' } or {
        exe = 'cc',
        why = 'C compiler for treesitter parsers',
        found = first_exe({ 'cc', 'gcc', 'clang' }),
        install = distro({ '', 'gcc / build-essential' }),
      },
      not is_win and {
        exe = 'clipboard (wl-copy / xclip)',
        why = 'clipboard=unnamedplus: yanks reach the system clipboard',
        found = first_exe({ 'wl-copy', 'xclip', 'xsel' }),
        hint = false,
        install = 'wl-clipboard (Wayland) or xclip (X11) from your package manager',
      } or false,
    },
  },
  {
    name = 'Lua (this config)',
    fts = { 'lua' },
    project = function(root)
      return exists(vim.fs.joinpath(root, 'stylua.toml')) or exists(vim.fs.joinpath(root, '.luarc.json'))
    end,
    tools = {
      {
        exe = 'lua-language-server',
        why = 'Lua LSP',
        install = pkg('LuaLS.lua-language-server', SCRIPT .. ' (GitHub release -> stdpath("data")/tools)'),
      },
      {
        exe = 'stylua',
        why = 'Lua format on save',
        install = pkg('JohnnyMorganz.StyLua', 'cargo install stylua --locked'),
      },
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
      {
        exe = 'dotnet',
        why = '.NET SDK (LSPs, builds)',
        install = pkg(
          'Microsoft.DotNet.SDK.10',
          'dotnet-sdk-10.0 (package manager), or dotnet-install.sh --channel 10.0'
        ),
      },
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
    windows = true, -- classic WebForms needs Visual Studio's MSBuild + .NET Framework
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
        why = 'webforms-tools: designer regeneration on save + ASPX language server (gd/grr in markup)',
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
        install = pkg(
          'Rustlang.Rustup, then: rustup default stable',
          "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh"
        ),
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
      {
        exe = 'taplo',
        why = 'Cargo.toml / TOML LSP',
        install = pkg('tamasfe.taplo', 'cargo install taplo-cli --locked'),
        fts = { 'toml' },
      },
      {
        exe = 'wgsl-analyzer',
        why = 'Bevy shader (.wgsl) LSP',
        fts = { 'wgsl' },
        optional = true,
        install = 'cargo install --locked --git https://github.com/wgsl-analyzer/wgsl-analyzer wgsl-analyzer',
      },
    },
  },
  {
    name = 'Zig (Advent of Code)',
    fts = { 'zig' },
    project = function(root)
      return exists(vim.fs.joinpath(root, 'build.zig')) or glob(root, '*/day-*/main.zig')
    end,
    tools = {
      { exe = 'zig', why = 'Zig compiler (zig run / zig test / zig fmt)', install = pkg('zig.zig', 'https://ziglang.org/download/') },
      {
        exe = 'zls',
        why = 'Zig LSP (version must match zig: 0.17.x with 0.17.x)',
        install = pkg('zigtools.zls', 'https://github.com/zigtools/zls/releases'),
      },
    },
  },
  {
    name = 'F# (Advent of Code)',
    fts = { 'fsharp' },
    tools = {
      { exe = 'dotnet', why = '.NET SDK (F# compiler)', install = pkg('Microsoft.DotNet.SDK.11', 'https://dot.net') },
      { exe = 'fsautocomplete', why = 'F# LSP', install = 'dotnet tool install -g fsautocomplete' },
      { exe = 'fantomas', why = 'F# format on save', install = 'dotnet tool install -g fantomas' },
    },
  },
  {
    name = 'Elixir (Advent of Code)',
    fts = { 'elixir', 'heex' },
    tools = {
      { exe = 'erl', why = 'Erlang/OTP (Elixir runtime)', install = pkg('Erlang.ErlangOTP', 'erlang (package manager)') },
      { exe = 'elixir', why = 'Elixir', install = pkg('Elixir.Elixir', 'elixir (package manager)') },
      { exe = 'mix', why = 'mix format on save', install = pkg('Elixir.Elixir', 'elixir (package manager)') },
      { exe = 'expert', why = 'Elixir LSP (official)', install = SCRIPT .. ' (GitHub release -> ~/.local/bin)' },
    },
  },
  {
    name = 'Ruby (Advent of Code)',
    fts = { 'ruby' },
    tools = {
      { exe = 'ruby', why = 'Ruby', install = pkg('RubyInstallerTeam.Ruby.4.0', 'ruby (package manager)') },
      { exe = 'ruby-lsp', why = 'Ruby LSP', install = 'gem install ruby-lsp' },
    },
  },
}

-- Drop Windows-only groups elsewhere (and the `false` slots of OS-specific tools).
M.groups = vim.tbl_filter(function(g)
  return is_win or not g.windows
end, M.groups)
for _, g in ipairs(M.groups) do
  local kept = {}
  for _, t in ipairs(g.tools) do
    if t then
      table.insert(kept, t)
    end
  end
  g.tools = kept
end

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
