-- VB.NET buffer tweaks. LSP tuning (debounce etc.) lives in lsp/vb_ls.lua:
-- client flags are read at attach time, so setting them here had no effect.
-- Semantic tokens stay on: vb-ls 0.4 serves visible-range tokens in ~5ms.
vim.api.nvim_create_autocmd('FileType', {
  pattern = { 'vbnet', 'vb' },
  callback = function(args)
    vim.treesitter.stop(args.buf) -- no VB parser; after/syntax/vbnet.vim highlights
    vim.wo.foldenable = false
  end,
})
