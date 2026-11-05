-- Language server wiring. Server definitions come from nvim-lspconfig's
-- lsp/*.lua (data only) plus our own lsp/*.lua and after/lsp/*.lua overrides.
-- Runs after plugins are loaded so nvim-lspconfig is on the runtimepath.
local is_windows = vim.fn.has('win32') == 1

vim.lsp.config('*', { root_markers = { '.git' } })

-- WebForms markup gets HTML + Tailwind intelligence (eComV4 uses Tailwind).
local function add_filetypes(server, fts)
  local base = vim.lsp.config[server] and vim.lsp.config[server].filetypes or {}
  vim.lsp.config(server, { filetypes = vim.list_extend(vim.deepcopy(base), fts) })
end
add_filetypes('html', { 'aspx' })
add_filetypes('tailwindcss', { 'aspx', 'razor' })
vim.lsp.config('tailwindcss', {
  settings = { tailwindCSS = { includeLanguages = { aspx = 'html', razor = 'html' } } },
})

local servers = {
  'luals',
  -- storefront: Astro + Solid + TypeScript
  'ts_ls',
  'astro',
  'tailwindcss',
  'eslint',
  'html',
  'cssls',
  'jsonls',
  -- rust / bevy
  'rust_analyzer',
}
-- Optional servers, enabled once scripts/install-tools.ps1 has installed them.
for server, exe in pairs({ taplo = 'taplo', wgsl_analyzer = 'wgsl-analyzer' }) do
  if vim.fn.executable(exe) == 1 then
    table.insert(servers, server)
  end
end
if is_windows then
  -- vb-ls is wired to Visual Studio's MSBuild for loading classic WebForms
  -- .vbproj/.sln; it is only useful on Windows.
  table.insert(servers, 'vb_ls')
end
vim.lsp.enable(servers)
-- roslyn (C#, Razor/Blazor) is enabled by roslyn.nvim itself.

-- Keymaps: Neovim 0.12 defaults are kept (grn rename, gra code action,
-- grr references, gri implementation, grt type definition, gO symbols,
-- K hover, [d ]d diagnostics, <C-s> signature help in insert mode).
vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('calum_lsp_attach', { clear = true }),
  callback = function(args)
    local map = function(lhs, rhs, desc)
      vim.keymap.set('n', lhs, rhs, { buffer = args.buf, desc = desc })
    end
    -- WebForms markup: the html server has no definitions, so gd searches
    -- the designer/code-behind instead (lua/util/aspx.lua).
    if vim.bo[args.buf].filetype ~= 'aspx' then
      map('gd', vim.lsp.buf.definition, 'Go to definition')
    end
    map('gl', vim.diagnostic.open_float, 'Line diagnostics')
  end,
})

vim.api.nvim_create_autocmd('FileType', {
  pattern = 'aspx',
  callback = function(args)
    vim.keymap.set('n', 'gd', function()
      require('util.aspx').definition()
    end, { buffer = args.buf, desc = 'Go to code-behind definition' })
  end,
})
