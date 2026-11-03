local web = { 'prettier' }

return {
  src = 'https://github.com/stevearc/conform.nvim',
  setup = function()
    require('conform').setup({
      formatters_by_ft = {
        lua             = { 'stylua' },
        javascript      = web,
        typescript      = web,
        javascriptreact = web,
        typescriptreact = web,
        json            = web,
        jsonc           = web,
        html            = web,
        css             = web,
        scss            = web,
        less            = web,
        astro           = web,
        markdown        = web,
        yaml            = web,
        graphql         = web,
        cs              = { 'csharpier' },
        rust            = { 'rustfmt' },
        -- WebForms markup: prettier and the html LSP both mangle <% %>.
        aspx            = { lsp_format = 'never' },
      },
      default_format_opts = {
        lsp_format = 'fallback',
      },
      format_on_save = false,
    })

    vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"

    vim.keymap.set('', '<leader>cf', function()
      require('conform').format({ async = true })
    end, { desc = 'Format buffer' })
  end,
}
