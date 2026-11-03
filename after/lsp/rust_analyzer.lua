-- Merged on top of nvim-lspconfig's lsp/rust_analyzer.lua.
return {
  settings = {
    ['rust-analyzer'] = {
      cargo = {
        -- Separate target dir (target/rust-analyzer) so rust-analyzer's
        -- checks never block or invalidate `cargo run`. Big win for Bevy,
        -- where a rebuild is expensive.
        targetDir = true,
        buildScripts = { enable = true },
      },
      check = { command = 'clippy' },
      procMacro = { enable = true }, -- Bevy derives (Component, Resource...)
      inlayHints = {
        closingBraceHints = { minLines = 40 },
      },
    },
  },
}
