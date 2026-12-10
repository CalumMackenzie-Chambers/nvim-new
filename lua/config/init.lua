require('config.tools')
require('config.options')
require('config.keymaps')
require('config.autocmds')
require('config.diagnostics')
require('config.plugins')
require('config.statusline').setup()
require('util.git').setup()
require('config.lsp')
require('runner').setup()
require('util.webforms').setup()
require('tools').setup()

-- VB.NET / vb-ls FileType tweaks are only useful when vb-ls actually runs.
if vim.fn.has('win32') == 1 then
  require('config.vb')
end
