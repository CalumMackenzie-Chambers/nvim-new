vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

-- Disable bundled plugins we don't use. Must run before runtime/plugin/*
-- is sourced, hence they live at the top of init.lua.
local disabled_builtins = {
  'gzip',
  'matchit',
  'matchparen',
  'netrw', 'netrwPlugin',
  'tar', 'tarPlugin',
  'tutor',
  'zip', 'zipPlugin',
}
for _, plugin in ipairs(disabled_builtins) do
  vim.g['loaded_' .. plugin] = 1
end
-- nvim.tohtml is opt-in in 0.12 (no need to disable).

vim.filetype.add({
  extension = {
    templ = 'templ',
    -- WebForms markup gets its own filetype so formatters/LSPs can target it
    -- precisely; it is still highlighted with the HTML parser (below).
    aspx = 'aspx',
    ascx = 'aspx',
    Master = 'aspx',
    master = 'aspx',
    axaml = 'xml', -- Avalonia
    postcss = 'css',
    vb = 'vbnet',
  },
})
vim.treesitter.language.register('html', 'aspx')

-- Options, keymaps, plugins, then LSP (lua/config/lsp.lua).
require('config')

vim.cmd.packadd('nvim.undotree')
vim.keymap.set('n', '<leader>u', '<cmd>Undotree<cr>', { desc = 'Undo tree' })
