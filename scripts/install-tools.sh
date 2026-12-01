#!/usr/bin/env bash
# Linux counterpart of install-tools.ps1: installs AND updates every external
# tool this config expects, plus the Rust toolchain and Neovim's plugins and
# parsers. Re-run it whenever you want to update (<leader>tcu runs it).
#
# Windows-only parts (vb-ls, webforms-tools, MSBuild) are skipped.
# Not covered: the .NET SDK (distro package dotnet-sdk-10.0, or
# dotnet-install.sh --channel 10.0) and Node itself (fnm install --lts).
#
# Usage: ~/.config/nvim/scripts/install-tools.sh
set -u

step() { printf '\n\033[36m== %s\033[0m\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

data="${XDG_DATA_HOME:-$HOME/.local/share}/nvim"
tools="$data/tools"
mkdir -p "$tools" "$HOME/.local/bin"
export PATH="$tools/node_modules/.bin:$HOME/.cargo/bin:$HOME/.dotnet/tools:$HOME/.local/bin:$PATH"

step 'system packages: git, ripgrep, fd, fzf, C compiler, clipboard, unzip'
if have pacman; then
  sudo pacman -S --needed --noconfirm git ripgrep fd fzf gcc unzip curl wl-clipboard xclip lua-language-server
elif have apt-get; then
  sudo apt-get update -qq
  sudo apt-get install -y git ripgrep fd-find fzf build-essential unzip curl wl-clipboard xclip
  # Debian/Ubuntu install fd as `fdfind`; fzf-lua looks for `fd`.
  have fd || ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
elif have dnf; then
  sudo dnf install -y git ripgrep fd-find fzf gcc unzip curl wl-clipboard xclip
elif have zypper; then
  sudo zypper install -y git ripgrep fd fzf gcc unzip curl wl-clipboard xclip
elif have brew; then
  brew install git ripgrep fd fzf
else
  echo 'Unknown package manager: install git ripgrep fd fzf gcc unzip curl yourself.'
fi

step 'lua-language-server'
if have pacman; then
  echo 'from pacman (above)'
else
  # No package on most distros: unpack the latest GitHub release into
  # $tools/lua-language-server (lua/config/tools.lua puts its bin/ on PATH).
  arch=$(uname -m); case "$arch" in x86_64) arch=x64 ;; aarch64) arch=arm64 ;; esac
  url=$(curl -fsSL https://api.github.com/repos/LuaLS/lua-language-server/releases/latest |
    grep -o "https://[^\"]*linux-$arch\.tar\.gz" | head -n1)
  if [ -n "$url" ]; then
    rm -rf "$tools/lua-language-server" && mkdir -p "$tools/lua-language-server"
    curl -fsSL "$url" | tar -xz -C "$tools/lua-language-server" && echo "installed $(basename "$url")"
  else
    echo 'could not find a LuaLS release for this architecture'
  fi
fi

step 'npm: web language servers + prettier + tree-sitter CLI -> nvim data/tools'
# Not `npm -g`: with fnm, globals live inside whichever Node version is
# active, so they vanish when a repo's .nvmrc switches version.
fnm_default="${FNM_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/fnm}/aliases/default/bin"
[ -d "$fnm_default" ] && export PATH="$fnm_default:$PATH"
if have npm; then
  npm install --prefix "$tools" \
    'typescript@~6' \
    typescript-language-server \
    @astrojs/language-server \
    @tailwindcss/language-server \
    vscode-langservers-extracted \
    prettier \
    tree-sitter-cli
else
  echo 'npm not found: install Node first (fnm install --lts && fnm default lts-latest)'
fi

step 'rust: toolchain + components'
if have rustup; then
  rustup update
  rustup component add rust-analyzer rustfmt clippy
else
  echo "rustup not found: curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh"
fi

step 'cargo: stylua, taplo, wgsl-analyzer (build from source, slow the first time)'
if have cargo; then
  cargo install --locked stylua
  cargo install --locked taplo-cli
  cargo install --locked --git https://github.com/wgsl-analyzer/wgsl-analyzer wgsl-analyzer
fi

step 'dotnet tools'
if have dotnet; then
  dotnet tool update -g roslyn-language-server --prerelease # C#, Razor/Blazor
  dotnet tool update -g csharpier
  dotnet tool update -g fsautocomplete # F# LSP
  dotnet tool update -g fantomas       # F# formatter
else
  echo 'dotnet not found: install dotnet-sdk-10.0 (package manager) or dotnet-install.sh --channel 10.0'
fi

step 'Advent of Code languages: zig + zls, elixir + expert, ruby + ruby-lsp'
# Keep zig and zls on the same minor version (0.17.x with 0.17.x).
if have pacman; then
  sudo pacman -S --needed --noconfirm zig zls elixir ruby
elif have apt-get; then
  sudo apt-get install -y elixir ruby-full
  have zig || echo 'zig: unpack https://ziglang.org/download/ into ~/.local/share and link zig into ~/.local/bin'
  have zls || echo 'zls: download the matching release from https://github.com/zigtools/zls/releases into ~/.local/bin'
else
  echo 'install zig, zls, elixir (with erlang) and ruby with your package manager (or mise/asdf)'
fi
if have gem; then gem install --user-install --no-document --conservative ruby-lsp; fi
# expert (official Elixir LSP): checksum-verified release binary -> ~/.local/bin/expert
if have curl && have sha256sum; then
  tag=$(curl -fsSL https://api.github.com/repos/elixir-lang/expert/releases/latest | grep -m1 '"tag_name"' | cut -d'"' -f4)
  if [ -n "$tag" ]; then
    arch=$(uname -m | sed 's/x86_64/amd64/; s/aarch64/arm64/')
    base="https://github.com/elixir-lang/expert/releases/download/$tag"
    tmp=$(mktemp -d)
    if curl -fsSL -o "$tmp/expert_linux_$arch" "$base/expert_linux_$arch" &&
      curl -fsSL "$base/expert_checksums.txt" | grep " ./expert_linux_$arch\$" | sed 's| ./| |' | (cd "$tmp" && sha256sum -c --quiet -); then
      install -m 755 "$tmp/expert_linux_$arch" "$HOME/.local/bin/expert" && echo "expert $tag"
    else
      echo 'expert: download or checksum failed, not installed'
    fi
    rm -rf "$tmp"
  fi
fi

step 'neovim: plugins + treesitter parsers'
nvim --headless '+lua vim.pack.update(nil, { force = true })' \
  '+lua require("nvim-treesitter").update():wait(300000)' +qa

printf '\n\033[32mDone. Restart Neovim, then run :checkhealth tools\033[0m\n'
