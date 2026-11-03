-- Data only: nvim-lspconfig ships lsp/<server>.lua files (cmd, filetypes,
-- root detection, server quirks) that vim.lsp.config picks up from the
-- runtimepath. No setup() call. Our own tweaks live in after/lsp/*.lua,
-- which are merged on top. Servers are enabled in init.lua.
return {
  src = 'https://github.com/neovim/nvim-lspconfig',
}
