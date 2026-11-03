-- File explorer: edit a directory like a buffer (rename = edit the line,
-- delete = dd, create = type a new line), then :w to apply.
-- Also sends LSP workspace/willRenameFiles, so TypeScript imports update
-- when you move/rename files here.
return {
  src = 'https://github.com/stevearc/oil.nvim',
  setup = function()
    require('oil').setup({
      default_file_explorer = true,
      view_options = { show_hidden = true },
      lsp_file_methods = { enabled = true, autosave_changes = 'unmodified' },
      keymaps = {
        -- Keep <C-h>/<C-l> for window navigation (lua/config/keymaps.lua).
        ['<C-h>'] = false,
        ['<C-l>'] = false,
        ['<C-x>'] = { 'actions.select', opts = { horizontal = true } },
        ['gR'] = 'actions.refresh',
        ['q'] = 'actions.close',
      },
    })

    vim.keymap.set('n', '-', '<cmd>Oil<cr>', { desc = 'Open parent directory' })
    vim.keymap.set('n', '<leader>e', '<cmd>Oil<cr>', { desc = 'Explorer (oil)' })
  end,
}
