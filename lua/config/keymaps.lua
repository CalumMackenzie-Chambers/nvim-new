local map = vim.api.nvim_set_keymap

-- The Neovim 0.12 LSP defaults are kept (grn, gra, grr, gri, grt, gO);
-- see lua/config/lsp.lua.

-- Double <Esc> leaves terminal mode (a single <Esc> still reaches the program).
vim.keymap.set('t', '<Esc><Esc>', [[<C-\><C-n>]], { desc = 'Exit terminal mode' })

-- ]e / [e: next/previous error only (]d / [d stop at every warning too).
vim.keymap.set('n', ']e', function()
  vim.diagnostic.jump({ count = 1, severity = vim.diagnostic.severity.ERROR })
end, { desc = 'Next error' })
vim.keymap.set('n', '[e', function()
  vim.diagnostic.jump({ count = -1, severity = vim.diagnostic.severity.ERROR })
end, { desc = 'Previous error' })

-- Inlay hints (inferred types, parameter names): off by default, toggle here.
vim.keymap.set('n', '<leader>ci', function()
  vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
end, { desc = 'Toggle inlay hints' })

-- Markup <-> code-behind (aspx/aspx.vb, razor/razor.cs, axaml/axaml.cs).
vim.keymap.set('n', '<leader>a', function()
  require('util.alternate').toggle()
end, { desc = 'Alternate (code-behind)' })

-- Toolchain update: runs scripts/install-tools.ps1 (LSPs, formatters, dotnet
-- tools, rustup, webforms, nvim plugins + parsers) in a terminal split.
vim.keymap.set('n', '<leader>tcu', function()
  local scripts = vim.fs.joinpath(vim.fn.stdpath('config'), 'scripts')
  local argv = vim.fn.has('win32') == 1
      and { 'pwsh', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', vim.fs.joinpath(scripts, 'install-tools.ps1') }
    or { 'bash', vim.fs.joinpath(scripts, 'install-tools.sh') }
  vim.cmd('botright 15new')
  vim.fn.jobstart(argv, {
    term = true,
    on_exit = function(_, code)
      vim.notify(
        code == 0 and 'Toolchain updated: restart Neovim to load updated plugins/servers'
          or ('install-tools.ps1 exited with ' .. code .. ' (see the terminal)'),
        code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
      )
    end,
  })
end, { desc = 'Toolchain update (install-tools.ps1)' })

-- Marked files (harpoon replacement, lua/util/marks.lua).
-- Workman home row right hand: n, e, o, i for files 1-4.
vim.keymap.set('n', '<leader>ha', function()
  require('util.marks').add()
end, { desc = 'Mark file' })
vim.keymap.set('n', '<leader>ht', function()
  require('util.marks').menu()
end, { desc = 'Marked files menu' })
for i, key in ipairs({ 'n', 'e', 'o', 'i' }) do
  vim.keymap.set('n', '<leader>h' .. key, function()
    require('util.marks').select(i)
  end, { desc = 'Marked file ' .. i })
end

-- Move windows with crtl + hjkl
map('n', '<C-h>', '<C-w>h', { noremap = true })
map('n', '<C-j>', '<C-w>j', { noremap = true })
map('n', '<C-k>', '<C-w>k', { noremap = true })
-- <C-l> is also Neovim 0.13's "clear multicursors" key: do that first if any.
local mcursor_ns = vim.api.nvim_create_namespace('nvim.multicursor')
vim.keymap.set('n', '<C-l>', function()
  if #vim.api.nvim_buf_get_extmarks(0, mcursor_ns, 0, -1, { limit = 1 }) > 0 then
    vim.api.nvim_buf_clear_namespace(0, mcursor_ns, 0, -1)
  else
    vim.cmd(vim.v.count1 .. 'wincmd l')
  end
end, { desc = 'Clear multicursors / window right' })

-- Resize windows with crtl + arrows
map('n', '<C-Up>', ':resize +2<CR>', { noremap = true })
map('n', '<C-Down>', ':resize -2<CR>', { noremap = true })
map('n', '<C-Left>', ':vertical resize +2<CR>', { noremap = true })
map('n', '<C-Right>', ':vertical resize -2<CR>', { noremap = true })

-- Move lines up and down with alt + jk
map('n', '<A-j>', ':m .+1<CR>==', { noremap = true })
map('n', '<A-k>', ':m .-2<CR>==', { noremap = true })

-- Change indenation with < and > in visual mode without losing selection
map('v', '<', '<gv', { noremap = true })
map('v', '>', '>gv', { noremap = true })

-- Paste without overwriting the default register
map('n', '<leader>p', '"0p', { noremap = true })
map('v', '<leader>p', '"0p', { noremap = true })

-- Delete without overwriting the default register
map('n', '<leader>d', '"_d', { noremap = true })
map('v', '<leader>d', '"_d', { noremap = true })

-- Shift + hl to move to start/end of line in visual and normal mode
map('n', '<S-h>', '^', { noremap = true })
map('n', '<S-l>', '$', { noremap = true })
map('v', '<S-h>', '^', { noremap = true })
map('v', '<S-l>', '$', { noremap = true })

-- Dealing with word wrap
map('n', 'j', "v:count == 0 ? 'gj' : 'j'", { noremap = true, expr = true, silent = true })
map('n', 'k', "v:count == 0 ? 'gk' : 'k'", { noremap = true, expr = true, silent = true })

-- Project runner (lua/runner; command sets in runners/*.lua and <repo>/.neovim/run.lua)
local function runner(fn)
  return function()
    require('runner')[fn]()
  end
end
vim.keymap.set('n', '<leader><leader>', runner('pick'), { desc = 'Run: pick command' })
vim.keymap.set('n', '<leader>rr', runner('rerun'), { desc = 'Run: rerun last' })
vim.keymap.set('n', '<leader>rd', runner('run_default'), { desc = 'Run: default command' })
vim.keymap.set('n', '<leader>ro', runner('toggle_output'), { desc = 'Run: toggle output' })
vim.keymap.set('n', '<leader>rs', runner('stop'), { desc = 'Run: stop' })
vim.keymap.set('n', '<leader>re', runner('edit'), { desc = 'Run: edit config' })
