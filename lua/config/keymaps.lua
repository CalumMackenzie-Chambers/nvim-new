local map = vim.api.nvim_set_keymap

-- The Neovim 0.12 LSP defaults are kept (grn, gra, grr, gri, grt, gO);
-- see lua/config/lsp.lua.

-- Double <Esc> leaves terminal mode (a single <Esc> still reaches the program).
vim.keymap.set('t', '<Esc><Esc>', [[<C-\><C-n>]], { desc = 'Exit terminal mode' })

-- Marked files (harpoon replacement, lua/util/marks.lua).
-- Workman home row right hand: n, e, o, i for files 1-4.
vim.keymap.set('n', '<leader>ha', function() require('util.marks').add() end,
  { desc = 'Mark file' })
vim.keymap.set('n', '<leader>ht', function() require('util.marks').menu() end,
  { desc = 'Marked files menu' })
for i, key in ipairs({ 'n', 'e', 'o', 'i' }) do
  vim.keymap.set('n', '<leader>h' .. key, function() require('util.marks').select(i) end,
    { desc = 'Marked file ' .. i })
end

-- Move windows with crtl + hjkl
map("n", "<C-h>", "<C-w>h", { noremap = true })
map("n", "<C-j>", "<C-w>j", { noremap = true })
map("n", "<C-k>", "<C-w>k", { noremap = true })
map("n", "<C-l>", "<C-w>l", { noremap = true })

-- Resize windows with crtl + arrows
map("n", "<C-Up>", ":resize +2<CR>", { noremap = true })
map("n", "<C-Down>", ":resize -2<CR>", { noremap = true })
map("n", "<C-Left>", ":vertical resize +2<CR>", { noremap = true })
map("n", "<C-Right>", ":vertical resize -2<CR>", { noremap = true })

-- Move lines up and down with alt + jk
map("n", "<A-j>", ":m .+1<CR>==", { noremap = true })
map("n", "<A-k>", ":m .-2<CR>==", { noremap = true })

-- Change indenation with < and > in visual mode without losing selection
map("v", "<", "<gv", { noremap = true })
map("v", ">", ">gv", { noremap = true })

-- Paste without overwriting the default register
map("n", "<leader>p", '"0p', { noremap = true })
map("v", "<leader>p", '"0p', { noremap = true })

-- Delete without overwriting the default register
map("n", "<leader>d", '"_d', { noremap = true })
map("v", "<leader>d", '"_d', { noremap = true })

-- Shift + hl to move to start/end of line in visual and normal mode
map("n", "<S-h>", "^", { noremap = true })
map("n", "<S-l>", "$", { noremap = true })
map("v", "<S-h>", "^", { noremap = true })
map("v", "<S-l>", "$", { noremap = true })

-- Dealing with word wrap
map("n", "j", "v:count == 0 ? 'gj' : 'j'", { noremap = true, expr = true, silent = true })
map("n", "k", "v:count == 0 ? 'gk' : 'k'", { noremap = true, expr = true, silent = true })

local project_runner = require('util.project_runner')

vim.keymap.set('n', '<leader><leader>', project_runner.show_run_menu, {
  noremap = true,
  silent = true,
  desc = 'Show project run menu'
})

vim.keymap.set('n', '<leader>rd', project_runner.run_default, {
  noremap = true,
  silent = true,
  desc = 'Run default project command'
})

vim.keymap.set('n', '<leader>rc', project_runner.create_example_config, {
  noremap = true,
  silent = true,
  desc = 'Create example run config'
})
