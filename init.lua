vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

local disabled_builtins = {
  'gzip',
  'matchit',
  'matchparen',
  'netrw',
  'netrwPlugin',
  'tar',
  'tarPlugin',
  'tutor',
  'zip',
  'zipPlugin',
}
for _, plugin in ipairs(disabled_builtins) do
  vim.g['loaded_' .. plugin] = 1
end

vim.filetype.add({
  extension = {
    templ = 'templ',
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

require('config')
