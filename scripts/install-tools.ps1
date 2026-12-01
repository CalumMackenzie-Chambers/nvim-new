# Installs AND updates every external tool this config expects on PATH,
# plus the Rust toolchain and Neovim's own plugins/parsers. Neovim just
# spawns executables by name, so anything installed here is picked up
# automatically — no Mason needed. Re-run it whenever you want to update.
#
# Not covered: .NET SDKs (winget upgrade Microsoft.DotNet.SDK.10, or the
# Visual Studio Installer) and Node itself (fnm install --lts).
#
# Usage: pwsh -File scripts/install-tools.ps1

$ErrorActionPreference = 'Continue'

function Step($msg) { Write-Host "`n== $msg" -ForegroundColor Cyan }

Step 'winget: CLI tools'
$winget = @(
  'tree-sitter.tree-sitter-cli', # nvim-treesitter (main) builds parsers with it
  'zig.zig',                     # C compiler for tree-sitter parser builds (+ Zig itself)
  'zigtools.zls',                # Zig LSP (keep its version in step with zig)
  'Erlang.ErlangOTP',            # Elixir runtime
  'Elixir.Elixir',
  'RubyInstallerTeam.Ruby.4.0',
  'LuaLS.lua-language-server',
  'JohnnyMorganz.StyLua',
  'sharkdp.fd',
  'BurntSushi.ripgrep.MSVC',
  'junegunn.fzf',
  'tamasfe.taplo'                # TOML LSP (Cargo.toml)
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
  @('vb-ls'),
  @('fsautocomplete'),                         # F# LSP
  @('fantomas')                                # F# formatter
)
foreach ($t in $dotnetTools) {
  dotnet tool update -g @t
}

# webforms-tools (designer generator) is private: packed from the local clone.
$wf = Join-Path $HOME 'projects\webforms-tools'
if (Test-Path $wf) {
  dotnet pack (Join-Path $wf 'src\WebForms.Cli') -c Release --nologo -v q
  dotnet tool update -g WebForms.Tools --add-source (Join-Path $wf 'artifacts\nupkg')
}

Step 'ruby: ruby-lsp'
if (Get-Command gem -ErrorAction SilentlyContinue) { gem install ruby-lsp --no-document --conservative }

Step 'elixir: expert (official Elixir LSP) -> ~/.local/bin'
$expertTag = gh api repos/elixir-lang/expert/releases/latest --jq .tag_name 2>$null
if ($expertTag) {
  $bin = Join-Path $HOME '.local\bin'; New-Item -ItemType Directory -Force $bin | Out-Null
  $base = "https://github.com/elixir-lang/expert/releases/download/$expertTag"
  $tmp = Join-Path $env:TEMP 'expert.exe'
  Invoke-WebRequest "$base/expert_windows_amd64.exe" -OutFile $tmp -UseBasicParsing
  # GitHub serves the checksum file as binary, so decode it before matching
  $sums = [Text.Encoding]::UTF8.GetString((Invoke-WebRequest "$base/expert_checksums.txt" -UseBasicParsing).Content)
  $want = (($sums -split "`n") | Where-Object { $_ -match 'expert_windows_amd64\.exe' }) -replace '\s.*$', ''
  if ((Get-FileHash $tmp -Algorithm SHA256).Hash -eq "$want".Trim()) {
    Move-Item $tmp (Join-Path $bin 'expert.exe') -Force; "expert $expertTag"
  } else { Remove-Item $tmp; Write-Warning 'expert checksum mismatch, not installed' }
}


Step 'rust: toolchain + components'
rustup update
rustup component add rust-analyzer rustfmt clippy

Step 'cargo: wgsl-analyzer (Bevy shader LSP; builds from source, slow the first time)'
cargo install --locked --git https://github.com/wgsl-analyzer/wgsl-analyzer wgsl-analyzer

Step 'neovim: plugins + treesitter parsers'
# Updates plugins (lockfile: nvim-pack-lock.json), then rebuilds parsers.
nvim --headless '+lua vim.pack.update(nil, { force = true })' '+lua require("nvim-treesitter").update():wait(300000)' +qa

Write-Host "`nDone. Restart Neovim, then run :checkhealth vim.lsp" -ForegroundColor Green
