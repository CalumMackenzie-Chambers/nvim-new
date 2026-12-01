local web = { 'prettier' }

return {
  src = 'https://github.com/stevearc/conform.nvim',
  setup = function()
    require('conform').setup({
      formatters_by_ft = {
        lua = { 'stylua' },
        javascript = web,
        typescript = web,
        javascriptreact = web,
        typescriptreact = web,
        json = web,
        jsonc = web,
        html = web,
        css = web,
        scss = web,
        less = web,
        astro = web,
        markdown = web,
        yaml = web,
        graphql = web,
        cs = { 'csharpier' },
        rust = { 'rustfmt' },
        zig = { 'zigfmt' },
        fsharp = { 'fantomas' },
        elixir = { 'mix' },
        -- WebForms markup: prettier and the html LSP both mangle <% %>.
        aspx = { lsp_format = 'never' },
        -- VB: the webforms server's formatter (Visual Studio's rules) rather
        -- than vb_ls's, when attached. Its first call takes ~1 s.
        vbnet = {
          lsp_format = 'prefer',
          timeout_ms = 3000,
          filter = function(client)
            local webforms = #vim.lsp.get_clients({ bufnr = 0, name = 'webforms' }) > 0
            return not webforms or client.name == 'webforms'
          end,
        },
      },
      default_format_opts = {
        lsp_format = 'fallback',
      },
      format_on_save = function(buf)
        return require('util.format').on_save(buf)
      end,
    })

    vim.api.nvim_create_user_command('FormatOnSaveToggle', function()
      vim.g.format_on_save = vim.g.format_on_save == false
      vim.notify('format on save: ' .. (vim.g.format_on_save and 'on' or 'off'))
    end, { desc = 'Toggle format on save (all buffers)' })

    vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"

    vim.keymap.set('', '<leader>cf', function()
      require('conform').format({ async = true })
    end, { desc = 'Format buffer' })
  end,
}
