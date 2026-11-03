# Installs every external tool this config expects on PATH.
# Neovim just spawns executables by name, so anything installed here is
# picked up automatically — no Mason needed. Safe to re-run (it upgrades).
#
# Usage: pwsh -File scripts/install-tools.ps1

$ErrorActionPreference = 'Continue'

function Step($msg) { Write-Host "`n== $msg" -ForegroundColor Cyan }

Step 'winget: CLI tools'
$winget = @(
  'tree-sitter.tree-sitter-cli', # nvim-treesitter (main) builds parsers with it
  'zig.zig',                     # C compiler for tree-sitter parser builds
  'LuaLS.lua-language-server',
  'JohnnyMorganz.StyLua',
  'sharkdp.fd',
  'BurntSushi.ripgrep.MSVC',
  'junegunn.fzf'
)
foreach ($id in $winget) {
  winget install --id $id --exact --silent --accept-package-agreements --accept-source-agreements |
    Select-String -Pattern 'Successfully|already installed|No newer' | Select-Object -First 1
}

Step 'npm: web language servers + prettier -> nvim-data/tools'
# Not `npm -g`: with fnm, globals live inside whichever Node version is active,
# so they vanish when a repo's .nvmrc switches version. Instead install into a
# fixed prefix; init.lua puts its .bin on PATH and runs LSPs with fnm's
# *default* Node (see lua/config/tools.lua).
$tools = Join-Path $env:LOCALAPPDATA 'nvim-data\tools'
$fnmDefault = Join-Path $env:APPDATA 'fnm\aliases\default'
if (Test-Path $fnmDefault) { $env:PATH = "$fnmDefault;$env:PATH" }
New-Item -ItemType Directory -Force $tools | Out-Null
npm install --prefix $tools `
  typescript@~6 ` # TS 7 drops tsserverlibrary.js, which astro-ls needs
  typescript-language-server `
  @astrojs/language-server `
  @tailwindcss/language-server `
  vscode-langservers-extracted `
  prettier

# npm writes three launchers per tool (sh script, .cmd, .ps1). Neovim's
# executable lookup picks the extensionless sh script, which Windows can't
# spawn (ENOENT). Keep only the .cmd/.ps1 launchers.
Get-ChildItem (Join-Path $tools 'node_modules\.bin') -File |
  Where-Object { $_.Extension -eq '' } | Remove-Item

Step 'dotnet tools'
$dotnetTools = @(
  @('roslyn-language-server', '--prerelease'), # C#, Razor/Blazor (cohosted)
  @('csharpier'),
  @('vb-ls')
)
foreach ($t in $dotnetTools) {
  dotnet tool update -g @t
}

Step 'rustup components'
rustup component add rust-analyzer rustfmt clippy

Write-Host "`nDone. Restart Neovim, then run :checkhealth vim.lsp" -ForegroundColor Green
