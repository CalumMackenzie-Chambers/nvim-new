-- Merged on top of nvim-lspconfig's lsp/astro.lua. astro-ls needs a
-- TypeScript SDK path: prefer the project's own node_modules/typescript,
-- fall back to the one in nvim-data/tools (installed by install-tools.ps1).
return {
  before_init = function(_, config)
    local tsdk = require('lspconfig.util').get_typescript_server_path(config.root_dir)
    if tsdk == '' then
      tsdk = vim.fs.joinpath(vim.fn.stdpath('data'), 'tools', 'node_modules', 'typescript', 'lib')
    end
    config.init_options = config.init_options or {}
    config.init_options.typescript = config.init_options.typescript or {}
    config.init_options.typescript.tsdk = tsdk
  end,
}
